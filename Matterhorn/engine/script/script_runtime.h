#pragma once

#include "base/compiler.h"
#include "base/hash_map.h"
#include "dom/element.h"
#include "net/event_loop.h"
#include "platform/thread.h"
#include "script/script_profiler.h"

#include "js/js.h"
#include "script/intl_data.h"
#include "script/style_declarations.h"
#include "script/web_data.h"

namespace mh::script {

class ScriptDocument;
struct BroadcastRegistration;
struct BroadcastDelivery;
struct WindowMessage;
struct LockRequest;
enum class LockNotice : u8;
struct WebStorageArea;

enum class ScriptClass : u8 {
    Node,
    FormNode,
    SelectNode,
    BlobUrl,
    WindowProperties,
    NodeCollection,
    NodeList,
    CanvasPath,
    CanvasQueue,
    TextDecoder,
    Compression,
    GraphicsContext,
    Count,
};

class NodeCollection;

class ScriptRuntime {
public:
    ScriptRuntime();
    ~ScriptRuntime();

    ScriptRuntime(const ScriptRuntime&) = delete;
    ScriptRuntime& operator=(const ScriptRuntime&) = delete;

    bool initialize(const char* backingDirectory = nullptr, const char* profile = nullptr);
    const char* profile() const { return m_profile; }
    js::Runtime* raw() const { return m_runtime; }
    js::ClassId classId(ScriptClass kind) const { return m_classes[static_cast<u32>(kind)]; }

    void installSharedKeys(js::Context* context, js::Value native);
    js::Value keptWindow(u32 id) const;
    void keepWindow(u32 id, js::Value window);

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
    static u64 deviceMemory();
    void collectGarbage();
    void scheduleClosedPages(net::EventLoop& loop);
    void collectClosedPages();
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
    u32 requestInterruption(u32 session = 0);
    using ExhaustionHandler = void (*)(void* opaque, u32 session);
    void addExhaustionHandler(ExhaustionHandler handler, void* opaque) { m_exhaustionHandlers.push({ handler, opaque }); }
    void removeExhaustionHandler(void* opaque);
    u32 openSession();
    void copySession(u32 source, u32 target);
    void closeSession(u32 session);
    bool clearSiteData();
    void recoverFromExhaustion();
    bool isExhausted() const { return m_exhausted; }
    void clearInterruption(u32 sequence);

    static constexpr usize kThreadStackSize = 4u << 20;
    static constexpr usize kStackLimit = 3u << 20;
    static constexpr u32 kTaskBudget = 0;

private:
    friend class ScriptDocument;
    friend class NodeCollection;
    struct SessionStorage {
        u32 session;
        Vector<char> origin;
        WebStorageArea* area;
    };
    Vector<ScriptDocument*, Pool::Script> m_windowDocuments;
    Vector<NodeCollection*, Pool::Script> m_collections;
    HashMap<dom::Node*, bool, DefaultHash<dom::Node*>, Pool::Script> m_heldRoots;
    Vector<WindowMessage*, Pool::Script> m_windowMessages;
    usize m_windowMessageBytes { 0 };
    usize m_portPackets { 0 };
    Vector<LockRequest*, Pool::Script> m_lockRequests;
    net::EventLoop* m_closedPageLoop { nullptr };
    net::TimerId m_closedPageTimer;
    net::EventLoop* m_lockLoop { nullptr };
    net::TimerId m_lockTimer;
    u64 m_lockNotices { 0 };
    u32 m_documentSerial { 0 };
    net::EventLoop* m_windowMessageLoop { nullptr };
    Vector<SessionStorage, Pool::Script> m_sessionStorage;
    Vector<ScriptDocument*, Pool::Script> m_storageDocuments;
    Vector<BroadcastRegistration*, Pool::Script> m_broadcastChannels;
    Vector<BroadcastDelivery*, Pool::Script> m_broadcastQueue;
    IntlCache m_intl;
    usize m_broadcastBytes { 0 };
    u32 m_nextBroadcastId { 1 };
    net::EventLoop* m_broadcastLoop { nullptr };
    net::TimerId m_broadcastTimer;

    static int interruptHandler(js::Runtime* runtime, void* opaque);
    static void observeCollection(js::Runtime* runtime, js::CollectionStage stage, void* opaque);
    void drainMicrotasks();
    void beginInterruptibleTask(net::EventLoop& loop);
    bool interruptionRequested(u32 session);
    bool runningScriptInterrupted();
    void runCollection(bool reclaimMappings);
    StyleValueCache& styleValues();

    js::Context* m_windowProxyContext { nullptr };
    js::Global m_windowProxyFactory;
    js::Global m_sharedKeys[kSharedKeyCount];
    ScriptDocument* m_proxyCaller { nullptr };
    js::Runtime* m_runtime { nullptr };
    const char* m_profile { nullptr };
#if defined(__APPLE__)
    u8 m_scriptCacheKey[32] {};
    bool m_hasScriptCacheKey { false };
#endif
    u32 m_workerCount { 0 };
    ScriptProfiler m_profiler;
    js::ClassId m_classes[static_cast<u32>(ScriptClass::Count)] {};
    net::EventLoop* m_microtaskLoop { nullptr };
    net::EventLoop* m_frameLoop { nullptr };
    u64 m_nextFrameCheck { 0 };
    u64 m_frameTime { 0 };
    u32 m_frameCount { 0 };
    bool m_yielding { false };
    u64 m_deadline { 0 };
    u32 m_depth { 0 };
    u32 m_taskSequence { 0 };
    u32 m_terminationNesting { 0 };
    u32 m_nativeCalls { 0 };
    bool m_callerHoldsNoNodes { false };
    bool m_startingDocument { false };
    u64 m_nextOpaqueOrigin { 0 };
    struct JobLayout {
        u64 fullTime { 0 };
        u64 restyleTime { 0 };
        u32 fullCount { 0 };
        u32 restyleCount { 0 };
    };
    JobLayout m_jobLayout;
    bool m_measuringJob { false };
    bool m_groupingWrappers { false };
    struct Interruption {
        u32 sequence;
        u32 session;
        u64 time;
    };
    platform::Mutex m_interruptionMutex;
    Vector<Interruption, Pool::Script> m_interruptions;
    u32 m_interruptionCount { 0 };
    u32 m_interruptionSequence { 0 };
    u64 m_taskStart { 0 };
    struct ExhaustionEntry {
        ExhaustionHandler handler;
        void* opaque;
    };
    Vector<ExhaustionEntry> m_exhaustionHandlers;
    u32 m_exhaustedSession { 0 };
    u32 m_nextSession { 1 };
    bool m_exhausted { false };
    StyleValueCache* m_styleValues { nullptr };
    js::Global m_realmKey;
    struct KeptWindow {
        u32 id;
        js::Weak object;
    };
    bool m_windowsLeft { false };
    Vector<KeptWindow*, Pool::Script> m_keptWindows;
};

}
