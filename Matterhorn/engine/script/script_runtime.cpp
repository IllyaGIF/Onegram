#include "script/script_runtime.h"
#include "script/script_document.h"
#include "script/idb_store.h"
#include "platform/system_memory.h"
#include "platform/trace.h"
#include "wasm/wasm_js.h"

#include "base/memory.h"
#include <lexbor/core/mem.h>
#include "platform/clock.h"

#ifdef __APPLE__
#include <sys/sysctl.h>
#else
#include <unistd.h>
#endif

namespace mh::script {

namespace {

constexpr u64 kScriptSliceMicroseconds = 8000;
constexpr u64 kForeignInterruptionDelay = 5000;
constexpr u64 kMinimumHeapLimit = 128u << 20;
constexpr u64 kMaximumHeapLimit = 1024u << 20;

}

u64 ScriptRuntime::deviceMemory()
{
    u64 memory = 0;
#ifdef __APPLE__
    int name[] = { CTL_HW, HW_MEMSIZE };
    size_t size = sizeof(memory);
    sysctl(name, 2, &memory, &size, nullptr, 0);
#else
    memory = static_cast<u64>(sysconf(_SC_PHYS_PAGES)) * static_cast<u64>(sysconf(_SC_PAGESIZE));
#endif
    return memory;
}

namespace {

usize pageHeapLimit()
{
    const u64 share = ScriptRuntime::deviceMemory() / 2;
    return static_cast<usize>(share < kMinimumHeapLimit ? kMinimumHeapLimit : share > kMaximumHeapLimit ? kMaximumHeapLimit : share);
}

}

ScriptRuntime::ScriptRuntime() = default;

bool ScriptRuntime::initialize(const char* backingDirectory, const char* profile)
{
    if (m_runtime)
        return true;
    m_profile = profile;
    js::RuntimeOptions options;
    options.opaque = this;
    options.stackSize = kStackLimit;
    options.heapLimit = pageHeapLimit();
    options.backingDirectory = backingDirectory;
    m_runtime = js::newRuntime(options);
    if (!m_runtime)
        return false;
    js::Scope scope(m_runtime);
    js::setRejectionTracker(m_runtime, &ScriptDocument::trackPromiseRejection);
    js::setInterruptHandler(m_runtime, &interruptHandler, this);
    js::setExhaustionHandler(m_runtime, [](void* opaque) {
        auto& runtime = *static_cast<ScriptRuntime*>(opaque);
        runtime.m_exhausted = true;
        runtime.m_exhaustedSession = ScriptDocument::runningSession(runtime);
    }, this);
    js::setCollectionHook(m_runtime, &observeCollection, this);
    return ScriptDocument::registerClasses(*this);
}

void ScriptRuntime::installSharedKeys(js::Context* context, js::Value native)
{
    for (usize index = 0; index < kSharedKeyCount; ++index) {
        js::Global& shared = m_sharedKeys[index];
        if (js::isUndefined(shared)) {
            const js::Value key = js::newPrivateSymbol(context, kSharedKeyNames[index]);
            if (!js::isException(key))
                shared = key;
        }
        js::setProperty(context, native, kSharedKeyNames[index], shared);
    }
    if (js::isUndefined(m_realmKey)) {
        const js::Value key = js::newPrivateSymbol(context, "realmKey");
        if (!js::isException(key))
            m_realmKey = key;
    }
    js::setProperty(context, native, "realmKey", m_realmKey);
}

StyleValueCache& ScriptRuntime::styleValues()
{
    if (!m_styleValues)
        m_styleValues = constructAt<StyleValueCache>(memory::allocate(Pool::Script, sizeof(StyleValueCache)));
    return *m_styleValues;
}

js::Value ScriptRuntime::keptWindow(u32 id) const
{
    for (const KeptWindow* window : m_keptWindows) {
        if (window->id == id)
            return window->object.get();
    }
    return js::kUndefined;
}

void ScriptRuntime::keepWindow(u32 id, js::Value object)
{
    for (usize index = m_keptWindows.size(); index; --index) {
        KeptWindow* window = m_keptWindows[index - 1];
        if (window->id != id && js::isObject(window->object.get()))
            continue;
        m_keptWindows.remove(index - 1);
        destroyAt(window);
        memory::deallocate(Pool::Script, window, sizeof(KeptWindow));
    }
    auto* window = constructAt<KeptWindow>(memory::allocate(Pool::Script, sizeof(KeptWindow)));
    window->id = id;
    window->object.set(object);
    m_keptWindows.push(window);
}

ScriptRuntime::~ScriptRuntime()
{
    if (m_closedPageTimer.isValid())
        m_closedPageLoop->cancel(m_closedPageTimer);
    if (m_styleValues) {
        destroyAt(m_styleValues);
        memory::deallocate(Pool::Script, m_styleValues, sizeof(StyleValueCache));
    }
    ScriptDocument::discardWindowMessages(*this);
    for (SessionStorage& store : m_sessionStorage)
        destroySessionStorage(store.area);
    if (m_windowProxyContext) {
        m_windowProxyFactory.reset();
        js::freeContext(m_windowProxyContext);
    }
    if (m_runtime) {
        for (js::Global& key : m_sharedKeys)
            key.reset();
        m_realmKey.reset();
        for (KeptWindow* window : m_keptWindows) {
            destroyAt(window);
            memory::deallocate(Pool::Script, window, sizeof(KeptWindow));
        }
        m_keptWindows.clear();
        js::setCollectionHook(m_runtime, nullptr, nullptr);
        wasm::unregisterRuntimeClasses(m_runtime);
        js::freeRuntime(m_runtime);
    }
}

void ScriptRuntime::observeCollection(js::Runtime*, js::CollectionStage stage, void* opaque)
{
    ScriptRuntime& runtime = *static_cast<ScriptRuntime*>(opaque);
    if (stage != js::CollectionStage::FullBegins) {
        ScriptDocument::collectYoungWrappers(runtime, stage);
        return;
    }
    if (runtime.m_groupingWrappers)
        return;
    runtime.m_groupingWrappers = true;
    ScriptDocument::groupWrappers(runtime);
    runtime.m_groupingWrappers = false;
}

bool ScriptRuntime::interruptionRequested(u32 session)
{
    if (m_exhausted || platform::awaitsRelease() || (m_deadline && platform::monotonicMilliseconds() > m_deadline))
        return true;
    if (m_startingDocument || !__atomic_load_n(&m_interruptionCount, __ATOMIC_ACQUIRE))
        return false;
    const u64 now = platform::monotonicMilliseconds();
    platform::MutexLocker locker(m_interruptionMutex);
    for (const Interruption& request : m_interruptions) {
        const u64 start = request.time > m_taskStart ? request.time : m_taskStart;
        if (!request.session || request.session == session || (m_depth && now >= start + kForeignInterruptionDelay))
            return true;
    }
    return false;
}

bool ScriptRuntime::runningScriptInterrupted()
{
    const bool selective = __atomic_load_n(&m_interruptionCount, __ATOMIC_ACQUIRE) != 0;
    return interruptionRequested(selective ? ScriptDocument::runningSession(*this) : 0);
}

int ScriptRuntime::interruptHandler(js::Runtime*, void* opaque)
{
    ScriptRuntime& runtime = *static_cast<ScriptRuntime*>(opaque);
    if (runtime.runningScriptInterrupted())
        return 1;
    if (runtime.m_callerHoldsNoNodes && runtime.m_depth == 1 && !runtime.m_nativeCalls && !runtime.m_yielding && !runtime.isTerminating())
        ScriptDocument::releaseNodesDuringScript(runtime);
    runtime.m_profiler.sample(runtime.m_runtime, platform::monotonicMicroseconds());
    if (!runtime.m_frameLoop || runtime.m_depth != 1 || runtime.m_yielding || runtime.isTerminating())
        return 0;
    const u64 start = platform::monotonicMicroseconds();
    if (start < runtime.m_nextFrameCheck || !runtime.m_frameLoop->hasWorkDuringScript())
        return 0;
    runtime.m_yielding = true;
    const bool ran = runtime.m_frameLoop->runDuringScript();
    runtime.m_yielding = false;
    const u64 end = ran ? platform::monotonicMicroseconds() : start;
    const u64 elapsed = end - start;
    runtime.m_profiler.resume(end);
    runtime.m_nextFrameCheck = end + (elapsed > kScriptSliceMicroseconds ? elapsed : kScriptSliceMicroseconds);
    if (ran) {
        ++runtime.m_frameCount;
        runtime.m_frameTime += elapsed;
    }
    return runtime.runningScriptInterrupted();
}

void ScriptRuntime::beginInterruptibleTask(net::EventLoop& loop)
{
    beginTask(kTaskBudget);
    if (m_depth == 1) {
        m_frameLoop = &loop;
        m_nextFrameCheck = platform::monotonicMicroseconds() + kScriptSliceMicroseconds;
    }
}

void ScriptRuntime::beginTask(u32 budgetMilliseconds)
{
    if (m_depth++ == 0) {
        ++m_taskSequence;
        m_taskStart = platform::monotonicMilliseconds();
        js::beginInterrupts(m_runtime);
        m_deadline = budgetMilliseconds ? platform::monotonicMilliseconds() + budgetMilliseconds : 0;
        if (platform::trace::enabled())
            m_profiler.beginTask(platform::monotonicMicroseconds());
    }
}

void ScriptRuntime::endTask()
{
    if (--m_depth != 0)
        return;
    js::endInterrupts(m_runtime);
    m_deadline = 0;
    m_frameLoop = nullptr;
    m_profiler.endTask();
    if (m_exhausted) {
        for (const auto& entry : m_exhaustionHandlers)
            entry.handler(entry.opaque, m_exhaustedSession);
    }
    if (m_frameCount) {
        platform::trace::event("js.yield", platform::trace::navigation(),
            "frames=%u paused_ms=%.3f", m_frameCount, m_frameTime / 1000.0);
        m_frameCount = 0;
        m_frameTime = 0;
    }
}

void ScriptRuntime::runMicrotasks(net::EventLoop& loop)
{
    m_microtaskLoop = &loop;
    drainMicrotasks();
}

void ScriptRuntime::drainMicrotasks()
{
    const u64 start = platform::monotonicMicroseconds();
    if (!js::hasPendingJobs(m_runtime)) {
        js::runMicrotasks(m_runtime);
        maintainMemory();
        return;
    }
    const u32 collections = js::collectionCount(m_runtime);
    beginInterruptibleTask(*m_microtaskLoop);
    m_jobLayout = {};
    m_measuringJob = true;
    const u64 pauseStart = m_frameTime;
    js::runMicrotasks(m_runtime);
    m_measuringJob = false;
    const u64 elapsed = platform::monotonicMicroseconds() - start;
    const u64 paused = m_frameTime - pauseStart;
    endTask();
    if (elapsed >= 50000)
        platform::trace::event("js.long_job", platform::trace::navigation(),
            "slice_ms=%.3f full_layouts=%u full_layout_ms=%.3f restyles=%u restyle_ms=%.3f gc_count=%u paused_ms=%.3f",
            elapsed / 1000.0, m_jobLayout.fullCount, m_jobLayout.fullTime / 1000.0,
            m_jobLayout.restyleCount, m_jobLayout.restyleTime / 1000.0, js::collectionCount(m_runtime) - collections, paused / 1000.0);
    maintainMemory();
}

static void traceMemory()
{
    if (!platform::trace::enabled())
        return;
    const auto kilobytes = [](Pool pool) { return memory::stats(pool).current >> 10; };
    platform::trace::event("memory", platform::trace::navigation(),
        "base_kib=%zu dom_kib=%zu style_kib=%zu layout_kib=%zu script_kib=%zu image_kib=%zu raster_kib=%zu font_kib=%zu network_kib=%zu",
        kilobytes(Pool::Base), kilobytes(Pool::Dom), kilobytes(Pool::Style), kilobytes(Pool::Layout), kilobytes(Pool::Script),
        kilobytes(Pool::Image), kilobytes(Pool::Raster), kilobytes(Pool::Font), kilobytes(Pool::Network));
}

void ScriptRuntime::collectGarbage()
{
    m_profiler.flush(platform::trace::navigation(), platform::monotonicMicroseconds());
    runCollection(true);
    lexbor_mem_release_spare();
    traceMemory();
}

void ScriptRuntime::scheduleClosedPages(net::EventLoop& loop)
{
    if (m_closedPageTimer.isValid())
        return;
    m_closedPageLoop = &loop;
    m_closedPageTimer = loop.scheduleIO([](void* opaque) { static_cast<ScriptRuntime*>(opaque)->collectClosedPages(); }, this);
}

void ScriptRuntime::collectClosedPages()
{
    if (!m_closedPageTimer.isValid())
        return;
    m_closedPageLoop->cancel(m_closedPageTimer);
    m_closedPageTimer = net::TimerId();
    platform::trace::Scope timing("js.gc");
    m_profiler.flush(platform::trace::navigation(), platform::monotonicMicroseconds());
    if (m_runtime && !js::collectClosedPage(m_runtime))
        platform::trace::event("js.code.discarded", platform::trace::navigation());
    traceMemory();
}

void ScriptRuntime::runCollection(bool reclaimMappings)
{
    platform::trace::Scope timing("js.gc");
    if (!m_runtime)
        return;
    if (reclaimMappings)
        js::lowMemory(m_runtime);
    else
        js::runGarbageCollector(m_runtime);
}

void ScriptRuntime::maintainMemory()
{
    if (!m_runtime)
        return;
    js::pumpPlatform(m_runtime);
    m_profiler.report(platform::trace::navigation(), platform::monotonicMicroseconds());
}

void ScriptRuntime::removeExhaustionHandler(void* opaque)
{
    for (usize index = 0; index < m_exhaustionHandlers.size(); ++index) {
        if (m_exhaustionHandlers[index].opaque == opaque) {
            m_exhaustionHandlers.remove(index);
            return;
        }
    }
}

u32 ScriptRuntime::openSession()
{
    return m_nextSession++;
}

void ScriptRuntime::copySession(u32 source, u32 target)
{
    for (usize index = 0; index < m_sessionStorage.size(); ++index) {
        if (m_sessionStorage[index].session != source)
            continue;
        WebStorageArea* area = copySessionStorage(*m_sessionStorage[index].area);
        if (!area)
            return;
        SessionStorage store { target, {}, area };
        const auto& origin = m_sessionStorage[index].origin;
        store.origin.append(origin.data(), origin.size());
        m_sessionStorage.push(move(store));
    }
}

void ScriptRuntime::closeSession(u32 session)
{
    for (usize index = m_sessionStorage.size(); index; --index) {
        if (m_sessionStorage[index - 1].session == session) {
            destroySessionStorage(m_sessionStorage[index - 1].area);
            m_sessionStorage.remove(index - 1);
        }
    }
}

bool ScriptRuntime::clearSiteData()
{
    for (SessionStorage& store : m_sessionStorage)
        destroySessionStorage(store.area);
    m_sessionStorage.clear();
    return clearStoredData(m_profile);
}

void ScriptRuntime::recoverFromExhaustion()
{
    collectGarbage();
    m_exhausted = false;
}

u32 ScriptRuntime::requestInterruption(u32 session)
{
    platform::MutexLocker locker(m_interruptionMutex);
    if (!++m_interruptionSequence)
        ++m_interruptionSequence;
    m_interruptions.push({ m_interruptionSequence, session, platform::monotonicMilliseconds() });
    __atomic_store_n(&m_interruptionCount, static_cast<u32>(m_interruptions.size()), __ATOMIC_RELEASE);
    return m_interruptionSequence;
}

void ScriptRuntime::clearInterruption(u32 sequence)
{
    if (!sequence)
        return;
    platform::MutexLocker locker(m_interruptionMutex);
    for (usize index = 0; index < m_interruptions.size(); ++index) {
        if (m_interruptions[index].sequence == sequence) {
            m_interruptions.remove(index);
            break;
        }
    }
    __atomic_store_n(&m_interruptionCount, static_cast<u32>(m_interruptions.size()), __ATOMIC_RELEASE);
}

}
