#include "script/script_runtime.h"
#include "platform/collation.h"
#include "platform/intl_format.h"
#include "script/script_document.h"
#include "script/idb_store.h"
#include "platform/trace.h"
#include "wasm/wasm_js.h"

#include "base/memory.h"
#include "platform/clock.h"
#include "platform/thread.h"

namespace mh::script {

namespace {

constexpr u64 kScriptSliceMicroseconds = 8000;

void* scriptCalloc(void* context, size_t count, size_t size)
{
    if (size && count > ~static_cast<usize>(0) / size)
        return nullptr;
    return static_cast<ScriptMemory*>(context)->allocate(count * size, true);
}

void* scriptMalloc(void* context, size_t size)
{
    return static_cast<ScriptMemory*>(context)->allocate(size);
}

void scriptFree(void* context, void* pointer)
{
    static_cast<ScriptMemory*>(context)->free(pointer);
}

void* scriptRealloc(void* context, void* pointer, size_t size)
{
    return static_cast<ScriptMemory*>(context)->reallocate(pointer, size);
}

size_t scriptUsableSize(const void* pointer)
{
    return ScriptMemory::usableSize(pointer);
}

const JSMallocFunctions kMallocFunctions { &scriptCalloc, &scriptMalloc, &scriptFree, &scriptRealloc, &scriptUsableSize };

class JitCompileThread {
public:
    JitCompileThread() = default;

    ~JitCompileThread()
    {
        {
            platform::MutexLocker locker(m_mutex);
            m_stopping = true;
            m_work.signal();
        }
        m_thread.join();
    }

    JitCompileThread(const JitCompileThread&) = delete;
    JitCompileThread& operator=(const JitCompileThread&) = delete;

    static bool submit(void* opaque, JSJitCompileJob* job)
    {
        return static_cast<JitCompileThread*>(opaque)->enqueue(job);
    }

    static void drain(void* opaque)
    {
        static_cast<JitCompileThread*>(opaque)->waitUntilIdle();
    }

    static void* reallocate(void*, void* pointer, size_t oldSize, size_t newSize)
    {
        if (!newSize) {
            memory::deallocate(Pool::Script, pointer, oldSize);
            return nullptr;
        }
        return memory::tryReallocate(Pool::Script, pointer, oldSize, newSize);
    }

private:
    bool enqueue(JSJitCompileJob* job)
    {
        platform::MutexLocker locker(m_mutex);
        if (m_stopping || m_unavailable)
            return false;
        if (!m_thread.isRunning() && !m_thread.start(&JitCompileThread::run, this, 256u << 10, "mh-jit")) {
            m_unavailable = true;
            platform::trace::event("js.jit.thread", platform::trace::navigation(), "started=0");
            return false;
        }
        m_queue.push(job);
        m_work.signal();
        return true;
    }

    void waitUntilIdle()
    {
        platform::MutexLocker locker(m_mutex);
        while (m_head < m_queue.size() || m_busy)
            m_idle.wait(m_mutex);
    }

    static void run(void* context)
    {
        static_cast<JitCompileThread*>(context)->process();
    }

    void process()
    {
        m_mutex.lock();
        for (;;) {
            while (m_head == m_queue.size() && !m_stopping)
                m_work.wait(m_mutex);
            if (m_head == m_queue.size())
                break;
            JSJitCompileJob* job = m_queue[m_head++];
            if (m_head == m_queue.size()) {
                m_queue.clear();
                m_head = 0;
            }
            m_busy = true;
            m_mutex.unlock();
            JS_RunJitCompileJob(job);
            m_mutex.lock();
            m_busy = false;
            if (m_head == m_queue.size())
                m_idle.broadcast();
        }
        m_mutex.unlock();
    }

    platform::Mutex m_mutex;
    platform::ConditionVariable m_work;
    platform::ConditionVariable m_idle;
    Vector<JSJitCompileJob*, Pool::Script> m_queue;
    usize m_head { 0 };
    bool m_busy { false };
    bool m_stopping { false };
    bool m_unavailable { false };
    platform::Thread m_thread;
};

JitCompileThread jitCompileThread;

}

ScriptRuntime::ScriptRuntime() = default;

bool ScriptRuntime::initialize(const char* backingDirectory, const char* profile)
{
    if (m_runtime)
        return true;
    m_profile = profile;
    if (!m_memory.configure(backingDirectory))
        return false;
    m_runtime = JS_NewRuntime2(&kMallocFunctions, &m_memory);
    if (!m_runtime)
        return false;
    JS_SetRuntimeOpaque(m_runtime, this);
    JS_SetHostPromiseRejectionTracker(m_runtime, &ScriptDocument::trackPromiseRejection, nullptr);
    JS_SetMemoryLimit(m_runtime, 0);
    JS_SetMaxStackSize(m_runtime, kStackLimit);
#if defined(__ANDROID__)
    JS_SetGCThreshold(m_runtime, 24u << 20);
#else
    JS_SetGCThreshold(m_runtime, 4u << 20);
#endif
    JS_SetInterruptHandler(m_runtime, &interruptHandler, this);
    JS_SetGCPrologue(m_runtime, &prepareCollection, this);
    const JSJitCompileExecutor compileExecutor { &JitCompileThread::submit, &JitCompileThread::drain, &JitCompileThread::reallocate, &jitCompileThread };
    JS_SetJitCompileExecutor(m_runtime, &compileExecutor);
    for (u32 index = 0; index < static_cast<u32>(ScriptClass::Count); ++index)
        JS_NewClassID(m_runtime, &m_classes[index]);
    wasm::registerRuntimeClasses(m_runtime);
    return true;
}

ScriptRuntime::~ScriptRuntime()
{
    ScriptDocument::discardWindowMessages(*this);
    for (SessionStorage& store : m_sessionStorage)
        destroySessionStorage(store.area);
    if (m_microtaskTimer.isValid())
        m_microtaskLoop->cancel(m_microtaskTimer);
    if (m_windowProxyContext) {
        JS_FreeValue(m_windowProxyContext, m_windowProxyFactory);
        JS_FreeContext(m_windowProxyContext);
    }
    for (const CachedCollator& cached : m_collators)
        platform::closeCollator(cached.collator);
    for (const CachedNumberFormatter& cached : m_numberFormatters)
        platform::closeNumberFormatter(cached.formatter);
    for (const CachedDateFormatter& cached : m_dateFormatters)
        platform::closeDateFormatter(cached.formatter);
    if (m_runtime) {
        JS_SetGCPrologue(m_runtime, nullptr, nullptr);
        m_profiler.clear(m_runtime);
        wasm::unregisterRuntimeClasses(m_runtime);
        JS_FreeRuntime(m_runtime);
    }
}

void ScriptRuntime::prepareCollection(JSRuntime*, void* opaque)
{
    ScriptRuntime& runtime = *static_cast<ScriptRuntime*>(opaque);
    if (runtime.m_groupingWrappers)
        return;
    runtime.m_groupingWrappers = true;
    ScriptDocument::groupWrappers(runtime);
    runtime.m_groupingWrappers = false;
}

bool ScriptRuntime::interruptionRequested() const
{
    return __atomic_load_n(&m_requestedInterruption, __ATOMIC_ACQUIRE) != 0
        || (m_deadline && platform::monotonicMilliseconds() > m_deadline);
}

int ScriptRuntime::interruptHandler(JSRuntime*, void* opaque)
{
    ScriptRuntime& runtime = *static_cast<ScriptRuntime*>(opaque);
    if (runtime.interruptionRequested())
        return 1;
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
    return runtime.interruptionRequested();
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
        m_deadline = budgetMilliseconds ? platform::monotonicMilliseconds() + budgetMilliseconds : 0;
        if (platform::trace::enabled())
            m_profiler.beginTask(platform::monotonicMicroseconds());
    }
}

void ScriptRuntime::endTask()
{
    if (--m_depth != 0)
        return;
    m_deadline = 0;
    m_frameLoop = nullptr;
    m_profiler.endTask();
    if (m_frameCount) {
        platform::trace::event("js.yield", platform::trace::navigation(),
            "frames=%u paused_ms=%.3f", m_frameCount, m_frameTime / 1000.0);
        m_frameCount = 0;
        m_frameTime = 0;
    }
}

void ScriptRuntime::runMicrotasks(net::EventLoop& loop)
{
    if (m_microtaskTimer.isValid())
        return;
    m_microtaskLoop = &loop;
    drainMicrotasks();
}

void ScriptRuntime::resumeMicrotasks(void* opaque)
{
    platform::trace::Scope timing("js.microtasks", platform::trace::navigation());
    auto& runtime = *static_cast<ScriptRuntime*>(opaque);
    runtime.m_microtaskTimer = {};
    runtime.drainMicrotasks();
}

void ScriptRuntime::drainMicrotasks()
{
    const u64 start = platform::monotonicMicroseconds();
    u64 last = start;
    u64 longest = 0;
    u64 longestPause = 0;
    JobLayout longestLayout;
    u32 collections = 0;
    u32 jobs = 0;
    beginInterruptibleTask(*m_microtaskLoop);
    bool deferred = false;
    while (JS_IsJobPending(m_runtime)) {
        if (__atomic_load_n(&m_requestedInterruption, __ATOMIC_ACQUIRE)) {
            JS_DiscardPendingJobs(m_runtime, nullptr);
            break;
        }
        m_jobLayout = {};
        const u32 beforeGC = JS_GetGCCount(m_runtime);
        JSContext* context = nullptr;
        m_measuringJob = true;
        const u64 frameStart = m_frameTime;
        const u64 jobStart = platform::monotonicMicroseconds();
        const int result = JS_ExecutePendingJob(m_runtime, &context);
        const u64 now = platform::monotonicMicroseconds();
        m_measuringJob = false;
        if (result < 0 && context)
            JS_FreeValue(context, JS_GetException(context));
        ++jobs;
        if (now - jobStart > longest) {
            longest = now - jobStart;
            longestPause = m_frameTime - frameStart;
            longestLayout = m_jobLayout;
            collections = JS_GetGCCount(m_runtime) - beforeGC;
        }
        last = now;
        if (now - start >= kScriptSliceMicroseconds && JS_IsJobPending(m_runtime)) {
            deferred = true;
            break;
        }
    }
    endTask();
    if (longest >= 50000)
        platform::trace::event("js.long_job", platform::trace::navigation(),
            "jobs=%u longest_ms=%.3f slice_ms=%.3f deferred=%d full_layouts=%u full_layout_ms=%.3f "
            "restyles=%u restyle_ms=%.3f gc_count=%u paused_ms=%.3f",
            jobs, longest / 1000.0, (last - start) / 1000.0, deferred,
            longestLayout.fullCount, longestLayout.fullTime / 1000.0,
            longestLayout.restyleCount, longestLayout.restyleTime / 1000.0, collections, longestPause / 1000.0);
    if (!deferred)
        maintainMemory();
    if (deferred && !m_microtaskTimer.isValid())
        m_microtaskTimer = m_microtaskLoop->scheduleCheckpoint(resumeMicrotasks, this);
}

void ScriptRuntime::collectGarbage()
{
    runCollection(true);
}

void ScriptRuntime::runCollection(bool reclaimMappings)
{
    platform::trace::Scope timing("js.gc");
    if (m_runtime) {
        JS_RunGC(m_runtime);
        m_collectionCount = JS_GetGCCount(m_runtime);
        if (reclaimMappings)
            m_memory.reclaim();
        m_lastCollectionSize = memory::stats(Pool::Script).current;
        m_lastCollectionTime = platform::monotonicMilliseconds();
    }
}

void ScriptRuntime::maintainMemory()
{
    if (!m_runtime)
        return;
    JS_InstallJitCode(m_runtime);
    usize size = memory::stats(Pool::Script).current;
    u64 now = platform::monotonicMilliseconds();
    if (now >= m_nextJitReport) {
        m_nextJitReport = now + 5000;
        JSJitStats stats {};
        int supported = JS_GetJitStats(m_runtime, &stats);
        platform::trace::event("js.jit", platform::trace::navigation(),
            "supported=%d disabled=%d compiled=%u failed=%u entries=%u bailouts=%u field_slow_paths=%u "
            "field_getter_hits=%u field_transitions=%u string_method_hits=%u generated_bytes=%llu background_compiled=%u",
            supported, stats.disabled, stats.compiled, stats.failed, stats.entries, stats.bailouts,
            stats.field_slow_paths, stats.field_getter_hits, stats.field_transitions, stats.string_method_hits,
            static_cast<unsigned long long>(stats.generated_bytes),
            stats.background_compiled);
    }
    m_profiler.report(m_runtime, platform::trace::navigation(), platform::monotonicMicroseconds());
    u32 collections = JS_GetGCCount(m_runtime);
    if (collections != m_collectionCount || size < m_lastCollectionSize) {
        if (collections != m_collectionCount)
            m_lastCollectionTime = now;
        m_collectionCount = collections;
        m_lastCollectionSize = size;
        return;
    }
    usize growth = size - m_lastCollectionSize;
    if (growth >= (16u << 20) && now - m_lastCollectionTime >= 500
        && (growth >= (32u << 20) || !m_microtaskLoop || !m_microtaskLoop->hasPostedTasks()))
        runCollection(false);
}

u32 ScriptRuntime::requestInterruption()
{
    u32 sequence = __atomic_add_fetch(&m_interruptionSequence, 1u, __ATOMIC_RELAXED);
    if (!sequence)
        sequence = __atomic_add_fetch(&m_interruptionSequence, 1u, __ATOMIC_RELAXED);
    __atomic_store_n(&m_requestedInterruption, sequence, __ATOMIC_RELEASE);
    return sequence;
}

void ScriptRuntime::clearInterruption(u32 sequence)
{
    if (sequence)
        __atomic_compare_exchange_n(&m_requestedInterruption, &sequence, 0u, false, __ATOMIC_RELEASE, __ATOMIC_RELAXED);
}

}
