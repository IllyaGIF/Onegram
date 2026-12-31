#include "js/js.h"
#include "js/v8_access.h"
#include "platform/clock.h"
#include "platform/current_thread.h"
#include "platform/system_memory.h"
#include "platform/trace.h"

#include <libplatform/libplatform.h>
#include <v8.h>

#include <memory>
#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <unordered_map>
#include <unordered_set>
#include <vector>

#if defined(__APPLE__)
bool CanAllocateJitPages();
#endif

namespace mh::js {

const bool kCompilesDetached = false;

#if defined(__APPLE__) && defined(__LP64__)
constexpr usize kPageCodeRange = 32 * 1024 * 1024;
constexpr usize kWorkerCodeRange = 8 * 1024 * 1024;
#endif

struct NativeEntry {
    enum class Kind : u8 { Plain, Magic, Getter, MagicGetter, MagicSetter, Constructor };
    void* function;
    int magic;
    int length;
    Kind kind;
    v8::Global<v8::FunctionTemplate> functionTemplate;
};

struct ClassRecord {
    ClassDefinition definition;
    ClassId id;
    v8::Global<v8::FunctionTemplate> constructor;
};

struct ObjectHolder {
    Runtime* runtime;
    ClassRecord* record;
    void* opaque;
    v8::Global<v8::Object> object;
    ObjectHolder* previous;
    ObjectHolder* next;
};

struct ModuleRecord {
    v8::Global<v8::Module> module;
    char* name;
};

struct ValueModule {
    v8::Global<v8::Module> module;
    v8::Global<v8::Value> value;
};

class Ticker {
public:
    explicit Ticker(v8::Isolate* isolate, v8::InterruptCallback callback)
        : m_isolate(isolate)
        , m_callback(callback)
    {
        pthread_mutex_init(&m_mutex, nullptr);
        pthread_cond_init(&m_wake, nullptr);
    }
    ~Ticker()
    {
        if (m_started) {
            pthread_mutex_lock(&m_mutex);
            m_stopping = true;
            pthread_cond_signal(&m_wake);
            pthread_mutex_unlock(&m_mutex);
            pthread_join(m_thread, nullptr);
        }
        pthread_cond_destroy(&m_wake);
        pthread_mutex_destroy(&m_mutex);
    }
    void begin()
    {
        __atomic_store_n(&m_active, true, __ATOMIC_SEQ_CST);
        if (!__atomic_load_n(&m_sleeping, __ATOMIC_SEQ_CST))
            return;
        pthread_mutex_lock(&m_mutex);
        if (!m_started)
            m_started = pthread_create(&m_thread, nullptr, [](void* self) -> void* {
                static_cast<Ticker*>(self)->run();
                return nullptr;
            }, this) == 0;
        if (m_started) {
            __atomic_store_n(&m_sleeping, false, __ATOMIC_SEQ_CST);
            pthread_cond_signal(&m_wake);
        }
        pthread_mutex_unlock(&m_mutex);
    }
    void end() { __atomic_store_n(&m_active, false, __ATOMIC_SEQ_CST); }

private:
    void run()
    {
        pthread_mutex_lock(&m_mutex);
        u32 idle = 0;
        while (!m_stopping) {
            if (idle > 32) {
                __atomic_store_n(&m_sleeping, true, __ATOMIC_SEQ_CST);
                if (!__atomic_load_n(&m_active, __ATOMIC_SEQ_CST)) {
                    while (m_sleeping && !m_stopping)
                        pthread_cond_wait(&m_wake, &m_mutex);
                }
                __atomic_store_n(&m_sleeping, false, __ATOMIC_SEQ_CST);
                idle = 0;
                continue;
            }
            pthread_mutex_unlock(&m_mutex);
            usleep(8000);
            if (__atomic_load_n(&m_active, __ATOMIC_SEQ_CST)) {
                m_isolate->RequestInterrupt(m_callback, nullptr);
                idle = 0;
            } else {
                ++idle;
            }
            pthread_mutex_lock(&m_mutex);
        }
        pthread_mutex_unlock(&m_mutex);
    }

    v8::Isolate* m_isolate;
    v8::InterruptCallback m_callback;
    pthread_mutex_t m_mutex;
    pthread_cond_t m_wake;
    pthread_t m_thread;
    bool m_active { false };
    bool m_sleeping { true };
    bool m_started { false };
    bool m_stopping { false };
};

struct Runtime {
    v8::Isolate* isolate;
    std::unique_ptr<Ticker> ticker;
    void* opaque;
    std::unique_ptr<v8::ArrayBuffer::Allocator> allocator;
    std::vector<NativeEntry> natives;
    std::vector<ClassRecord*> classes;
    std::unordered_set<Context*> retired;
    std::unordered_map<const char*, v8::Global<v8::UnboundScript>> builtins;
    ObjectHolder* holders;
    ObjectHolder* dead;
    v8::Global<v8::Value> exception;
    v8::Global<v8::Object> windowGuard;
    bool hasException;
    bool terminated;
    u32 depth;
    u32 callbacks;
    Context* entered;
    u32 collections;
    CollectionHook collectionHook;
    void* collectionOpaque;
    int (*interrupt)(Runtime*, void*);
    void* interruptOpaque;
    void (*exhaustion)(void*);
    void* exhaustionOpaque;
    void (*rejection)(Context*, Value, Value, bool);
    ModuleLoader loader;
    usize occupiedHeap;
    usize youngHeap;
    alignas(8) u64 restrainedUntil { 0 };
};

struct ConstructorRecord {
    v8::Global<v8::Object> prototype;
    v8::Global<v8::Function> constructor;
    ClassId classId;
};

constexpr u32 kRecentConstructorShift = 26;
constexpr u32 kRecentConstructors = 1u << (32 - kRecentConstructorShift);

struct Context {
    Runtime* runtime;
    void* opaque;
    v8::Global<v8::Context> handle;
    v8::Global<v8::Context> weak;
    v8::Global<v8::Value> indexedLookup;
    v8::Global<v8::Function> domException;
    std::unordered_multimap<int, ConstructorRecord> constructors;
    ConstructorRecord* recentConstructors[kRecentConstructors];
    std::vector<v8::Global<v8::Object>> classPrototypes;
    std::unordered_multimap<int, ModuleRecord> modules;
    std::vector<ValueModule> valueModules;
};

namespace {

constexpr int kOpaqueField = 0;
constexpr int kRecordField = 1;
constexpr int kHolderField = 2;
constexpr int kFirstSlot = 3;
constexpr int kWindowProxyFields = 7;
constexpr int kContextField = 1;
constexpr int kReclaimPasses = 2;
constexpr usize kHeapReserve = 16 * 1024 * 1024;
constexpr usize kStandardYoungGeneration = 0;
constexpr usize kRestrainedYoungCapacity = 8 * 1024 * 1024;
constexpr u64 kRestraintTime = 60000;
constexpr double kRestoredHeapShare = 0.75;
constexpr usize kRetainedHeapLimit = 40 * 1024 * 1024;
constexpr usize kRetainedHeapGrowth = 8 * 1024 * 1024;

v8::Platform* platform;
pthread_once_t once = PTHREAD_ONCE_INIT;
pthread_key_t currentKey;
Runtime* engineRuntime;
usize engineThread;
bool generatesCode;

bool canGenerateCode()
{
#if defined(__APPLE__)
    return CanAllocateJitPages();
#else
    return true;
#endif
}

class BufferAllocator final : public v8::ArrayBuffer::Allocator {
public:
    void* Allocate(size_t length) override { return admits(length) ? calloc(length ? length : 1, 1) : nullptr; }
    void* AllocateUninitialized(size_t length) override { return admits(length) ? malloc(length ? length : 1) : nullptr; }
    void Free(void* data, size_t) override { free(data); }

private:
    static constexpr size_t kLargeBuffer = 1u << 20;

    static bool admits(size_t length)
    {
        if (length >= kLargeBuffer && !platform::hasRoomFor(length)) {
            platform::trace::event("js.buffer.refused", platform::trace::navigation(), "bytes=%zu", length);
            return false;
        }
        memory::noteGrowth(length);
        return true;
    }
};

class RelievedPlatform final : public v8::Platform {
public:
    explicit RelievedPlatform(v8::Platform& platform)
        : m_platform(platform)
    {
    }

    v8::PageAllocator* GetPageAllocator() override { return m_platform.GetPageAllocator(); }
    v8::ThreadIsolatedAllocator* GetThreadIsolatedAllocator() override { return m_platform.GetThreadIsolatedAllocator(); }
    size_t GetZeroSegmentSize() override { return m_platform.GetZeroSegmentSize(); }
    void OnCriticalMemoryPressure() override { platform::reportShortage(~static_cast<usize>(0)); }
    int NumberOfWorkerThreads() override { return m_platform.NumberOfWorkerThreads(); }
    std::shared_ptr<v8::TaskRunner> GetForegroundTaskRunner(v8::Isolate* isolate, v8::TaskPriority priority) override
    {
        return m_platform.GetForegroundTaskRunner(isolate, priority);
    }
    bool IdleTasksEnabled(v8::Isolate* isolate) override { return m_platform.IdleTasksEnabled(isolate); }
    std::unique_ptr<v8::ScopedBoostablePriority> CreateBoostablePriorityScope() override { return m_platform.CreateBoostablePriorityScope(); }
    std::unique_ptr<v8::ScopedBlockingCall> CreateBlockingScope(v8::BlockingType type) override { return m_platform.CreateBlockingScope(type); }
    double MonotonicallyIncreasingTime() override { return m_platform.MonotonicallyIncreasingTime(); }
    int64_t CurrentClockTimeMilliseconds() override { return m_platform.CurrentClockTimeMilliseconds(); }
    double CurrentClockTimeMillis() override { return m_platform.CurrentClockTimeMillis(); }
    double CurrentClockTimeMillisecondsHighResolution() override { return m_platform.CurrentClockTimeMillisecondsHighResolution(); }
    StackTracePrinter GetStackTracePrinter() override { return m_platform.GetStackTracePrinter(); }
    v8::TracingController* GetTracingController() override { return m_platform.GetTracingController(); }
    void DumpWithoutCrashing() override { m_platform.DumpWithoutCrashing(); }
    v8::HighAllocationThroughputObserver* GetHighAllocationThroughputObserver() override { return m_platform.GetHighAllocationThroughputObserver(); }

protected:
    std::unique_ptr<v8::JobHandle> CreateJobImpl(v8::TaskPriority priority, std::unique_ptr<v8::JobTask> task, const v8::SourceLocation& location) override
    {
        return m_platform.CreateJob(priority, std::move(task), location);
    }
    void PostTaskOnWorkerThreadImpl(v8::TaskPriority priority, std::unique_ptr<v8::Task> task, const v8::SourceLocation& location) override
    {
        m_platform.PostTaskOnWorkerThread(priority, std::move(task), location);
    }
    void PostDelayedTaskOnWorkerThreadImpl(v8::TaskPriority priority, std::unique_ptr<v8::Task> task, double delay, const v8::SourceLocation& location) override
    {
        m_platform.PostDelayedTaskOnWorkerThread(priority, std::move(task), delay, location);
    }

private:
    v8::Platform& m_platform;
};

void initialize()
{
    pthread_key_create(&currentKey, nullptr);
    generatesCode = canGenerateCode();
    platform::trace::event("js.jit", platform::trace::navigation(), "allowed=%d", generatesCode);
    v8::V8::SetFlagsFromString("--bytecode-old-time=86400");
    if (!generatesCode)
        v8::V8::SetFlagsFromString("--jitless");
    platform = v8::platform::NewDefaultPlatform(1).release();
    v8::V8::InitializePlatform(new RelievedPlatform(*platform));
    v8::V8::Initialize();
    access::installUnicodeTables();
}

Runtime* current()
{
    if (platform::currentThread() == engineThread)
        return engineRuntime;
    return static_cast<Runtime*>(pthread_getspecific(currentKey));
}

void setCurrent(Runtime* runtime)
{
    if (platform::currentThread() == engineThread)
        engineRuntime = runtime;
    else
        pthread_setspecific(currentKey, runtime);
}

Runtime* runtimeFor(v8::Isolate* isolate)
{
    return static_cast<Runtime*>(isolate->GetData(0));
}

Context* contextFor(v8::Local<v8::Context> context)
{
    return static_cast<Context*>(access::contextPointer(context, kContextField));
}

template <typename T> uptr& slotOf(v8::Local<T>& local)
{
    static_assert(sizeof(local) == sizeof(uptr));
    return reinterpret_cast<uptr&>(local);
}

template <typename T> Value handle(v8::Local<T> local)
{
    return Value { slotOf(local) };
}

template <typename T> Value handle(v8::MaybeLocal<T> maybe)
{
    v8::Local<T> local;
    return maybe.ToLocal(&local) ? handle(local) : kException;
}

template <typename T> v8::Local<T> raw(uptr slot)
{
    v8::Local<T> local;
    slotOf(local) = slot;
    return local;
}

v8::Local<v8::Value> local(v8::Isolate* isolate, Value value)
{
    switch (value.slot) {
    case 0:
    case 1:
        return v8::Undefined(isolate);
    case 2:
        return v8::Null(isolate);
    case 3:
        return v8::True(isolate);
    case 4:
        return v8::False(isolate);
    }
    return raw<v8::Value>(value.slot);
}

v8::Local<v8::Value> local(Runtime* runtime, Value value)
{
    return local(runtime->isolate, value);
}

v8::Local<v8::Context> local(Context* context)
{
    return context->handle.IsEmpty() ? context->weak.Get(context->runtime->isolate) : reinterpret_cast<v8::Local<v8::Context>&>(context->handle);
}

v8::Local<v8::Object> object(Value value)
{
    if (!value.isHandle())
        return {};
    const auto handle = raw<v8::Value>(value.slot);
    return handle->IsObject() ? handle.As<v8::Object>() : v8::Local<v8::Object>();
}

v8::Local<v8::Value> key(Key name)
{
    return raw<v8::Value>(name.slot);
}

v8::Local<v8::String> name(v8::Isolate* isolate, const char* text)
{
    return v8::String::NewFromUtf8(isolate, text, v8::NewStringType::kInternalized).FromMaybe(v8::String::Empty(isolate));
}

struct Entered {
    explicit Entered(Context* context)
        : m_context(context)
    {
        if (context->runtime->entered != context) {
            m_previous = context->runtime->entered;
            m_switched = true;
            context->runtime->entered = context;
            local(context)->Enter();
        }
    }
    ~Entered()
    {
        if (m_switched) {
            local(m_context)->Exit();
            m_context->runtime->entered = m_previous;
        }
    }
    Context* m_context;
    Context* m_previous { nullptr };
    bool m_switched { false };
};

struct HostCallback {
    explicit HostCallback(Runtime* runtime)
        : runtime(runtime)
        , previous(runtime->entered)
    {
        runtime->entered = nullptr;
    }
    ~HostCallback() { runtime->entered = previous; }
    Runtime* runtime;
    Context* previous;
};

Value keep(Runtime* runtime, v8::TryCatch& attempt)
{
    if (attempt.HasTerminated()) {
        if (runtime->callbacks) {
            runtime->terminated = true;
        } else {
            runtime->terminated = false;
            runtime->isolate->CancelTerminateExecution();
        }
        runtime->exception.Reset(runtime->isolate, v8::String::NewFromUtf8Literal(runtime->isolate, "Script interrupted"));
        runtime->hasException = true;
        return kException;
    }
    if (attempt.HasCaught()) {
        runtime->exception.Reset(runtime->isolate, attempt.Exception());
        runtime->hasException = true;
    }
    return kException;
}

Value raise(Runtime* runtime, v8::Local<v8::Value> error)
{
    runtime->exception.Reset(runtime->isolate, error);
    runtime->hasException = true;
    return kException;
}

using ErrorFactory = v8::Local<v8::Value> (*)(v8::Local<v8::String>, v8::Local<v8::Value>);

Value raise(Context* context, ErrorFactory factory, const char* format, va_list arguments)
{
    char buffer[512];
    vsnprintf(buffer, sizeof(buffer), format, arguments);
    Entered entered(context);
    return raise(context->runtime, factory(raw<v8::String>(newString(context, buffer).slot), {}));
}

void complete(const v8::FunctionCallbackInfo<v8::Value>& info, Runtime* runtime, Value result)
{
    auto output = info.GetReturnValue();
    switch (result.slot) {
    case 0:
        if (runtime->terminated)
            return;
        if (runtime->hasException) {
            const auto error = runtime->exception.Get(runtime->isolate);
            runtime->exception.Reset();
            runtime->hasException = false;
            runtime->isolate->ThrowException(error);
        } else {
            runtime->isolate->ThrowException(v8::Exception::Error(v8::String::NewFromUtf8Literal(runtime->isolate, "Unknown failure")));
        }
        return;
    case 1:
        return;
    case 2:
        output.SetNull();
        return;
    case 3:
        output.Set(true);
        return;
    case 4:
        output.Set(false);
        return;
    }
    output.Set(raw<v8::Value>(result.slot));
}

struct Arguments {
    Arguments(const v8::FunctionCallbackInfo<v8::Value>& info, int minimum)
        : count(info.Length())
    {
        const int total = count > minimum ? count : minimum;
        values = total > 16 ? static_cast<Value*>(malloc(sizeof(Value) * total)) : inlineValues();
        for (int index = 0; index < count; ++index)
            values[index] = handle(info[index]);
        for (int index = count; index < total; ++index)
            values[index] = kUndefined;
    }
    ~Arguments()
    {
        if (values != inlineValues())
            free(values);
    }
    int count;
    Value* values;

private:
    Value* inlineValues() { return reinterpret_cast<Value*>(m_inline); }

    alignas(Value) unsigned char m_inline[16 * sizeof(Value)];
};

struct Callback {
    explicit Callback(v8::Isolate* isolate)
        : runtime(runtimeFor(isolate))
        , context(contextFor(isolate->GetCurrentContext()))
        , previous(runtime->entered)
    {
        runtime->entered = context;
        ++runtime->depth;
        ++runtime->callbacks;
    }
    Callback(v8::Isolate* isolate, v8::Local<v8::Object> holder)
        : Callback(isolate)
    {
        v8::Local<v8::Context> owner;
        if (!holder->GetCreationContext().ToLocal(&owner))
            return;
        Context* target = contextFor(owner);
        if (!target || target == context)
            return;
        owner->Enter();
        realm = owner;
        context = target;
        runtime->entered = target;
    }
    ~Callback()
    {
        if (!realm.IsEmpty())
            realm->Exit();
        --runtime->callbacks;
        --runtime->depth;
        runtime->entered = previous;
    }
    Runtime* runtime;
    Context* context;
    Context* previous;
    v8::Local<v8::Context> realm;
};

void invoke(const v8::FunctionCallbackInfo<v8::Value>& info)
{
    Callback callback(info.GetIsolate());
    const NativeEntry& entry = callback.runtime->natives[info.DataV2().As<v8::Value>().As<v8::Int32>()->Value()];
    const Value self = entry.kind == NativeEntry::Kind::Constructor ? handle(info.NewTarget()) : handle(info.This());
    Value result;
    switch (entry.kind) {
    case NativeEntry::Kind::Getter:
        result = reinterpret_cast<NativeGetter>(entry.function)(callback.context, self);
        break;
    case NativeEntry::Kind::MagicGetter:
        result = reinterpret_cast<NativeMagicGetter>(entry.function)(callback.context, self, entry.magic);
        break;
    case NativeEntry::Kind::MagicSetter:
        result = reinterpret_cast<NativeMagicSetter>(entry.function)(callback.context, self, info.Length() ? handle(info[0]) : kUndefined, entry.magic);
        break;
    default: {
        if (entry.kind == NativeEntry::Kind::Constructor && !info.IsConstructCall()) {
            throwTypeError(callback.context, "Constructor requires 'new'");
            result = kException;
            break;
        }
        Arguments arguments(info, entry.length);
        const void* function = entry.function;
        const int magic = entry.magic;
        if (entry.kind == NativeEntry::Kind::Magic)
            result = reinterpret_cast<NativeMagicFunction>(const_cast<void*>(function))(callback.context, self, arguments.count, arguments.values, magic);
        else
            result = reinterpret_cast<NativeFunction>(const_cast<void*>(function))(callback.context, self, arguments.count, arguments.values);
    }
    }
    complete(info, callback.runtime, result);
}

struct BoundData {
    void* function;
    int magic;
    int length;
    int count;
};

void invokeBound(const v8::FunctionCallbackInfo<v8::Value>& info)
{
    Callback callback(info.GetIsolate());
    const auto context = local(callback.context);
    const auto store = info.DataV2().As<v8::Value>().As<v8::Array>();
    const auto read = [&](u32 index) { return store->Get(context, index).ToLocalChecked(); };
    auto* function = reinterpret_cast<NativeDataFunction>(read(0).As<v8::External>()->Value(v8::kExternalPointerTypeTagDefault));
    const int magic = read(1).As<v8::Int32>()->Value();
    const int minimum = read(2).As<v8::Int32>()->Value();
    Value data[4];
    const int count = static_cast<int>(store->Length()) - 3;
    for (int index = 0; index < count; ++index)
        data[index] = handle(read(index + 3));
    Arguments arguments(info, minimum);
    complete(info, callback.runtime, function(callback.context, handle(info.This()), arguments.count, arguments.values, magic, data));
}

Value makeFunction(Context* context, NativeEntry::Kind kind, void* function, const char* label, int length, int magic)
{
    Runtime* runtime = context->runtime;
    auto* isolate = runtime->isolate;
    usize index = 0;
    auto& natives = runtime->natives;
    while (index < natives.size() && !(natives[index].function == function && natives[index].magic == magic
        && natives[index].kind == kind && natives[index].length == length))
        ++index;
    if (index == natives.size()) {
        natives.push_back({ function, magic, length, kind, {} });
        const bool constructs = kind == NativeEntry::Kind::Constructor;
        auto created = v8::FunctionTemplate::New(isolate, &invoke, v8::Integer::New(isolate, static_cast<int>(index)), {}, length,
            constructs ? v8::ConstructorBehavior::kAllow : v8::ConstructorBehavior::kThrow);
        if (label)
            created->SetClassName(name(isolate, label));
        natives[index].functionTemplate.Reset(isolate, created);
    }
    Entered entered(context);
    return handle(natives[index].functionTemplate.Get(isolate)->GetFunction(local(context)));
}

void collected(const v8::WeakCallbackInfo<ObjectHolder>& info)
{
    ObjectHolder* holder = info.GetParameter();
    holder->object.Reset();
    if (holder->previous)
        holder->previous->next = holder->next;
    else
        holder->runtime->holders = holder->next;
    if (holder->next)
        holder->next->previous = holder->previous;
    holder->next = holder->runtime->dead;
    holder->runtime->dead = holder;
}

void finalizeDead(Runtime* runtime)
{
    while (ObjectHolder* holder = runtime->dead) {
        runtime->dead = holder->next;
        if (holder->opaque)
            holder->record->definition.finalize(runtime, holder->opaque);
        delete holder;
    }
}

void contextCollected(const v8::WeakCallbackInfo<Context>& info)
{
    Context* context = info.GetParameter();
    context->runtime->retired.erase(context);
    context->weak.Reset();
    delete context;
}

size_t heapNearlyFull(void* data, size_t current, size_t initial)
{
    Runtime* runtime = static_cast<Runtime*>(data);
    v8::HeapStatistics statistics;
    runtime->isolate->GetHeapStatistics(&statistics);
    if (statistics.used_heap_size() < current / 2)
        return current;
    runtime->isolate->TerminateExecution();
    if (runtime->exhaustion)
        runtime->exhaustion(runtime->exhaustionOpaque);
    return current + std::max(initial / 4, kHeapReserve);
}

void observeCollection(v8::Isolate* isolate, CollectionStage stage)
{
    Runtime* runtime = runtimeFor(isolate);
    if (!runtime->collectionHook)
        return;
    HostCallback callback(runtime);
    v8::HandleScope scope(isolate);
    runtime->collectionHook(runtime, stage, runtime->collectionOpaque);
}

void beginMarking(v8::Isolate* isolate, v8::GCType, v8::GCCallbackFlags, void*)
{
    observeCollection(isolate, CollectionStage::FullBegins);
}

void beginCollection(v8::Isolate* isolate, v8::GCType, v8::GCCallbackFlags, void*)
{
    ++runtimeFor(isolate)->collections;
    observeCollection(isolate, CollectionStage::FullBegins);
}

void beginYoungCollection(v8::Isolate* isolate, v8::GCType, v8::GCCallbackFlags, void*)
{
    observeCollection(isolate, CollectionStage::YoungBegins);
}

void endYoungCollection(v8::Isolate* isolate, v8::GCType, v8::GCCallbackFlags, void*)
{
    observeCollection(isolate, CollectionStage::YoungEnds);
    Runtime* runtime = runtimeFor(isolate);
    v8::HeapStatistics statistics;
    isolate->GetHeapStatistics(&statistics);
    const usize size = statistics.used_heap_size();
    if (size > runtime->youngHeap)
        memory::noteGrowth(size - runtime->youngHeap);
    runtime->youngHeap = size;
    if (platform::monotonicMilliseconds() < __atomic_load_n(&runtime->restrainedUntil, __ATOMIC_RELAXED))
        access::shrinkYoungGeneration(isolate, kRestrainedYoungCapacity);
}

void interrupted(v8::Isolate* isolate, void*)
{
    Runtime* runtime = runtimeFor(isolate);
    HostCallback callback(runtime);
    if (runtime->interrupt && runtime->interrupt(runtime, runtime->interruptOpaque))
        isolate->TerminateExecution();
}

void rejected(v8::PromiseRejectMessage message)
{
    const auto event = message.GetEvent();
    if (event != v8::kPromiseRejectWithNoHandler && event != v8::kPromiseHandlerAddedAfterReject)
        return;
    const auto promise = message.GetPromise();
    Runtime* runtime = runtimeFor(v8::Isolate::GetCurrent());
    if (!runtime->rejection)
        return;
    v8::Local<v8::Context> created;
    if (!promise->GetCreationContext(v8::Isolate::GetCurrent()).ToLocal(&created))
        return;
    Context* context = contextFor(created);
    if (context && context->opaque)
        runtime->rejection(context, handle(promise), message.GetValue().IsEmpty() ? kUndefined : handle(message.GetValue()), event == v8::kPromiseHandlerAddedAfterReject);
}

const ModuleRecord* moduleRecord(Context* context, v8::Local<v8::Module> module)
{
    const auto range = context->modules.equal_range(module->GetIdentityHash());
    for (auto entry = range.first; entry != range.second; ++entry) {
        if (entry->second.module == module)
            return &entry->second;
    }
    return nullptr;
}

v8::Local<v8::Value> takeError(Runtime* runtime)
{
    v8::Local<v8::Value> error = v8::Undefined(runtime->isolate);
    if (runtime->hasException)
        error = runtime->exception.Get(runtime->isolate);
    runtime->exception.Reset();
    runtime->hasException = false;
    return error;
}

void isolateThrow(v8::Isolate* isolate, const char* message)
{
    isolate->ThrowException(v8::Exception::ReferenceError(name(isolate, message)));
}

v8::MaybeLocal<v8::Module> resolveModule(v8::Local<v8::Context> scope, v8::Local<v8::String> specifier, v8::Local<v8::FixedArray> assertions, v8::Local<v8::Module> referrer)
{
    Context* context = contextFor(scope);
    Runtime* runtime = context->runtime;
    HostCallback callback(runtime);
    const auto* record = moduleRecord(context, referrer);
    v8::String::Utf8Value wanted(runtime->isolate, specifier);
    if (!runtime->loader.normalize) {
        isolateThrow(runtime->isolate, "Module imports are unavailable");
        return {};
    }
    Value attributes = kUndefined;
    if (assertions->Length()) {
        const auto values = v8::Object::New(runtime->isolate);
        for (int index = 0; index + 2 < assertions->Length(); index += 3) {
            if (values->Set(scope, assertions->Get(index).As<v8::Value>(), assertions->Get(index + 1).As<v8::Value>()).IsNothing())
                return {};
        }
        attributes = handle(values);
    }
    char* resolved = runtime->loader.normalize(context, record ? record->name : "", *wanted ? *wanted : "", attributes);
    Value module = resolved ? runtime->loader.load(context, resolved) : kException;
    free(resolved);
    if (isException(module)) {
        runtime->isolate->ThrowException(takeError(runtime));
        return {};
    }
    return raw<v8::Module>(module.slot);
}

v8::MaybeLocal<v8::Promise> importModule(v8::Local<v8::Context> scope, v8::Local<v8::Data>, v8::Local<v8::Value> referrer, v8::Local<v8::String> specifier, v8::Local<v8::FixedArray> assertions)
{
    Context* context = contextFor(scope);
    Runtime* runtime = context->runtime;
    auto* isolate = runtime->isolate;
    HostCallback callback(runtime);
    v8::Local<v8::Promise::Resolver> resolver;
    if (!v8::Promise::Resolver::New(scope).ToLocal(&resolver))
        return {};
    v8::String::Utf8Value base(isolate, referrer);
    v8::String::Utf8Value wanted(isolate, specifier);
    Value attributes = kUndefined;
    if (assertions->Length()) {
        const auto values = v8::Object::New(isolate);
        for (int index = 0; index + 1 < assertions->Length(); index += 2) {
            if (values->Set(scope, assertions->Get(index).As<v8::Value>(), assertions->Get(index + 1).As<v8::Value>()).IsNothing())
                return {};
        }
        attributes = handle(values);
    }
    const Value result = runtime->loader.import ? runtime->loader.import(context, *base ? *base : "", *wanted ? *wanted : "", attributes) : kException;
    const auto settled = isException(result) ? resolver->Reject(scope, takeError(runtime)) : resolver->Resolve(scope, local(runtime, result));
    if (settled.IsNothing())
        return {};
    return resolver->GetPromise();
}

void prepareMeta(v8::Local<v8::Context> scope, v8::Local<v8::Module> module, v8::Local<v8::Object> meta)
{
    Context* context = contextFor(scope);
    HostCallback callback(context->runtime);
    const auto* record = moduleRecord(context, module);
    if (record && context->runtime->loader.meta)
        context->runtime->loader.meta(context, record->name, handle(meta));
}

int attributesOf(int flags)
{
    int attributes = v8::None;
    if (!(flags & kWritable))
        attributes |= v8::ReadOnly;
    if (!(flags & kEnumerable))
        attributes |= v8::DontEnum;
    if (!(flags & kConfigurable))
        attributes |= v8::DontDelete;
    return attributes;
}

template <typename Info> const Exotic& exoticOf(const Info& info)
{
    return *static_cast<const Exotic*>(info.DataV2().template As<v8::Value>().template As<v8::External>()->Value(v8::kExternalPointerTypeTagDefault));
}

void throwPending(Runtime* runtime)
{
    if (!runtime->terminated)
        runtime->isolate->ThrowException(takeError(runtime));
}

template <typename Info> int findProperty(const Info& info, v8::Local<v8::Value> wanted, Property& property)
{
    Callback callback(info.GetIsolate(), info.Holder());
    const int found = exoticOf(info).find(callback.context, handle(info.Holder()), Key { handle(wanted).slot }, &property);
    if (found < 0)
        throwPending(callback.runtime);
    return found;
}

v8::Local<v8::Value> indexValue(v8::Isolate* isolate, u32 index)
{
    return v8::Integer::NewFromUnsigned(isolate, index);
}

v8::Intercepted intercepted(bool handled) { return handled ? v8::Intercepted::kYes : v8::Intercepted::kNo; }

template <typename Info> v8::Intercepted getExotic(v8::Local<v8::Value> wanted, const Info& info)
{
    Property property;
    const int found = findProperty(info, wanted, property);
    if (found > 0)
        info.GetReturnValue().Set(local(info.GetIsolate(), property.value));
    return intercepted(found);
}

template <typename Info> Value readElement(const Info& info, u32 index)
{
    void* opaque = access::internalPointer(info.Holder(), kOpaqueField);
    if (!opaque)
        return kUndefined;
    Callback callback(info.GetIsolate(), info.Holder());
    const Value value = exoticOf(info).at(callback.context, opaque, index);
    if (isException(value))
        throwPending(callback.runtime);
    return value;
}

v8::Intercepted getExoticElement(u32 index, const v8::PropertyCallbackInfo<v8::Value>& info)
{
    if (!exoticOf(info).at)
        return getExotic(indexValue(info.GetIsolate(), index), info);
    const Value value = readElement(info, index);
    if (isException(value))
        return v8::Intercepted::kYes;
    if (isUndefined(value))
        return v8::Intercepted::kNo;
    info.GetReturnValue().Set(local(info.GetIsolate(), value));
    return v8::Intercepted::kYes;
}

template <typename Info> v8::Intercepted queryExotic(v8::Local<v8::Value> wanted, const Info& info)
{
    Property property;
    const int found = findProperty(info, wanted, property);
    if (found > 0)
        info.GetReturnValue().Set(attributesOf(property.flags));
    return intercepted(found);
}

v8::Intercepted queryExoticElement(u32 index, const v8::PropertyCallbackInfo<v8::Integer>& info)
{
    if (!exoticOf(info).at)
        return queryExotic(indexValue(info.GetIsolate(), index), info);
    const Exotic& exotic = exoticOf(info);
    const void* opaque = exotic.knows ? access::internalPointer(info.Holder(), kOpaqueField) : nullptr;
    if (!opaque || !exotic.knows(opaque, index)) {
        const Value value = readElement(info, index);
        if (isException(value))
            return v8::Intercepted::kYes;
        if (isUndefined(value))
            return v8::Intercepted::kNo;
    }
    info.GetReturnValue().Set(attributesOf(kEnumerable | kConfigurable | (exotic.assign ? kWritable : 0)));
    return v8::Intercepted::kYes;
}

template <typename Info> bool refuses(v8::Local<v8::Value> wanted, const Info& info)
{
    Callback callback(info.GetIsolate(), info.Holder());
    const Exotic& exotic = exoticOf(info);
    const int reserved = exotic.reserves ? exotic.reserves(callback.context, handle(info.Holder()), Key { handle(wanted).slot }) : 0;
    if (reserved < 0)
        throwPending(callback.runtime);
    return reserved != 0;
}

template <typename Info> v8::Intercepted deleteExotic(v8::Local<v8::Value> wanted, const Info& info)
{
    Property property;
    const int found = exoticOf(info).permanent ? 1 : findProperty(info, wanted, property);
    if (found > 0)
        info.GetReturnValue().Set(false);
    return intercepted(found);
}

template <typename Info> bool assignExotic(v8::Local<v8::Value> wanted, v8::Local<v8::Value> value, const Info& info)
{
    if (!exoticOf(info).assign)
        return false;
    Callback callback(info.GetIsolate(), info.Holder());
    const int assigned = exoticOf(info).assign(callback.context, handle(info.Holder()), Key { handle(wanted).slot }, handle(value));
    if (assigned < 0)
        throwPending(callback.runtime);
    return assigned != 0;
}

template <typename Info> v8::Intercepted defineExotic(v8::Local<v8::Value> wanted, const v8::PropertyDescriptor& descriptor, const Info& info)
{
    if (descriptor.has_value() && assignExotic(wanted, descriptor.value(), info))
        return v8::Intercepted::kYes;
    if (!refuses(wanted, info))
        return v8::Intercepted::kNo;
    if (info.ShouldThrowOnError())
        info.GetIsolate()->ThrowException(v8::Exception::TypeError(name(info.GetIsolate(), exoticOf(info).refusal)));
    info.GetReturnValue().Set(false);
    return v8::Intercepted::kYes;
}

template <typename Info> v8::Intercepted setExotic(v8::Local<v8::Value> wanted, v8::Local<v8::Value> value, const Info& info)
{
    return assignExotic(wanted, value, info) ? v8::Intercepted::kYes : defineExotic(wanted, v8::PropertyDescriptor(), info);
}

void enumerate(const v8::PropertyCallbackInfo<v8::Array>& info, bool indices)
{
    Callback callback(info.GetIsolate(), info.Holder());
    const Exotic& exotic = exoticOf(info);
    if (!exotic.names)
        return;
    Vector<PropertyName> names;
    if (exotic.names(callback.context, handle(info.Holder()), names) < 0) {
        throwPending(callback.runtime);
        return;
    }
    std::vector<v8::Local<v8::Value>> values;
    for (const PropertyName& entry : names) {
        const auto value = key(entry.key);
        if (value->IsNumber() == indices)
            values.push_back(value);
    }
    info.GetReturnValue().Set(v8::Array::New(info.GetIsolate(), values.data(), values.size()));
}

void installExotic(v8::Isolate* isolate, v8::Local<v8::ObjectTemplate> target, const Exotic& exotic)
{
    const auto data = v8::External::New(isolate, const_cast<Exotic*>(&exotic), v8::kExternalPointerTypeTagDefault);
    if (exotic.indexed) {
        target->SetHandler(v8::IndexedPropertyHandlerConfiguration(
            &getExoticElement,
            [](u32 index, v8::Local<v8::Value> value, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return setExotic(indexValue(info.GetIsolate(), index), value, info); },
            &queryExoticElement,
            [](u32 index, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return deleteExotic(indexValue(info.GetIsolate(), index), info); },
            [](const v8::PropertyCallbackInfo<v8::Array>& info) { enumerate(info, true); },
            [](u32 index, const v8::PropertyDescriptor& descriptor, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return defineExotic(indexValue(info.GetIsolate(), index), descriptor, info); },
            nullptr, data));
    }
    if (exotic.named) {
        target->SetHandler(v8::NamedPropertyHandlerConfiguration(
            [](v8::Local<v8::Name> name, const v8::PropertyCallbackInfo<v8::Value>& info) { return getExotic(name, info); },
            [](v8::Local<v8::Name> name, v8::Local<v8::Value> value, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return setExotic(name, value, info); },
            [](v8::Local<v8::Name> name, const v8::PropertyCallbackInfo<v8::Integer>& info) { return queryExotic(name, info); },
            [](v8::Local<v8::Name> name, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return deleteExotic(name, info); },
            [](const v8::PropertyCallbackInfo<v8::Array>& info) { enumerate(info, false); },
            [](v8::Local<v8::Name> name, const v8::PropertyDescriptor& descriptor, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return defineExotic(name, descriptor, info); },
            nullptr, data, static_cast<v8::PropertyHandlerFlags>(static_cast<int>(v8::PropertyHandlerFlags::kOnlyInterceptStrings)
                | (exotic.yieldsToProperties ? static_cast<int>(v8::PropertyHandlerFlags::kNonMasking) : 0))));
    }
    if (exotic.immutablePrototype)
        target->SetImmutableProto();
}

int globalIndex(v8::Isolate* isolate, v8::Local<v8::Object> holder, Value index, Value& result)
{
    Callback callback(isolate, holder);
    if (!callback.context || callback.context->indexedLookup.IsEmpty())
        return 0;
    result = call(callback.context, handle(callback.context->indexedLookup.Get(isolate)), kUndefined, 1, &index);
    if (isException(result)) {
        throwPending(callback.runtime);
        return -1;
    }
    return !isUndefined(result);
}

v8::Intercepted refuseIndex(const v8::PropertyCallbackInfo<v8::Boolean>& info)
{
    if (info.ShouldThrowOnError())
        info.GetIsolate()->ThrowException(v8::Exception::TypeError(name(info.GetIsolate(), "Indexed properties of a window cannot be changed")));
    info.GetReturnValue().Set(false);
    return v8::Intercepted::kYes;
}

v8::Local<v8::ObjectTemplate> globalTemplate(v8::Isolate* isolate)
{
    auto result = v8::ObjectTemplate::New(isolate);
    result->SetHandler(v8::IndexedPropertyHandlerConfiguration(
        [](u32 index, const v8::PropertyCallbackInfo<v8::Value>& info) {
            Value value;
            const int found = globalIndex(info.GetIsolate(), info.Holder(), handle(indexValue(info.GetIsolate(), index)), value);
            if (found > 0)
                info.GetReturnValue().Set(local(info.GetIsolate(), value));
            return intercepted(found);
        },
        [](u32, v8::Local<v8::Value>, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return refuseIndex(info); },
        [](u32 index, const v8::PropertyCallbackInfo<v8::Integer>& info) {
            Value value;
            const int found = globalIndex(info.GetIsolate(), info.Holder(), handle(indexValue(info.GetIsolate(), index)), value);
            if (found > 0)
                info.GetReturnValue().Set(static_cast<int>(v8::ReadOnly));
            return intercepted(found);
        },
        [](u32 index, const v8::PropertyCallbackInfo<v8::Boolean>& info) {
            Value value;
            const int found = globalIndex(info.GetIsolate(), info.Holder(), handle(indexValue(info.GetIsolate(), index)), value);
            if (found <= 0)
                return intercepted(found);
            if (info.ShouldThrowOnError())
                info.GetIsolate()->ThrowException(v8::Exception::TypeError(name(info.GetIsolate(), "Indexed properties of a window cannot be changed")));
            info.GetReturnValue().Set(false);
            return v8::Intercepted::kYes;
        },
        [](const v8::PropertyCallbackInfo<v8::Array>& info) {
            Value total;
            u32 count = 0;
            if (globalIndex(info.GetIsolate(), info.Holder(), kUndefined, total) > 0) {
                Context* context = contextFor(info.Holder()->GetCreationContext(info.GetIsolate()).ToLocalChecked());
                toUint32(context, &count, total);
            }
            std::vector<v8::Local<v8::Value>> values;
            for (u32 index = 0; index < count; ++index)
                values.push_back(indexValue(info.GetIsolate(), index));
            info.GetReturnValue().Set(v8::Array::New(info.GetIsolate(), values.data(), values.size()));
        },
        [](u32, const v8::PropertyDescriptor&, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return refuseIndex(info); },
        nullptr));
    return result;
}

template <typename... Arguments> bool askGuard(v8::Isolate* isolate, const char* question, v8::Local<v8::Value>& answer, Arguments... arguments)
{
    const auto scope = isolate->GetCurrentContext();
    const auto guard = runtimeFor(isolate)->windowGuard.Get(isolate);
    v8::Local<v8::Value> method;
    v8::Local<v8::Value> values[] { arguments... };
    return !guard.IsEmpty() && guard->Get(scope, name(isolate, question)).ToLocal(&method) && method->IsFunction()
        && method.As<v8::Function>()->Call(scope, guard, static_cast<int>(sizeof...(arguments)), values).ToLocal(&answer);
}

v8::Intercepted settled(v8::Isolate* isolate, bool answered) { return intercepted(answered || isolate->HasPendingException()); }

template <typename Info> v8::Intercepted guardedRead(v8::Local<v8::Value> key, const Info& info)
{
    v8::Local<v8::Value> answer;
    const bool answered = askGuard(info.GetIsolate(), "get", answer, info.Holder(), key);
    if (answered)
        info.GetReturnValue().Set(answer);
    return settled(info.GetIsolate(), answered);
}

template <typename Info> v8::Intercepted guardedWrite(v8::Local<v8::Value> key, v8::Local<v8::Value> value, const Info& info)
{
    v8::Local<v8::Value> answer;
    return settled(info.GetIsolate(), askGuard(info.GetIsolate(), "set", answer, info.Holder(), key, value));
}

template <typename Info> v8::Intercepted guardedQuery(v8::Local<v8::Value> key, const Info& info)
{
    v8::Local<v8::Value> answer;
    const bool answered = askGuard(info.GetIsolate(), "attributes", answer, info.Holder(), key) && answer->IsInt32();
    if (answered)
        info.GetReturnValue().Set(answer.As<v8::Int32>()->Value());
    return settled(info.GetIsolate(), answered);
}

template <typename Info> v8::Intercepted guardedDescription(v8::Local<v8::Value> key, const Info& info)
{
    v8::Local<v8::Value> answer;
    const bool answered = askGuard(info.GetIsolate(), "getOwnPropertyDescriptor", answer, info.Holder(), key);
    if (answered)
        info.GetReturnValue().Set(answer);
    return settled(info.GetIsolate(), answered);
}

template <typename Info> void guardedNames(const char* question, const Info& info)
{
    v8::Local<v8::Value> answer;
    if (askGuard(info.GetIsolate(), question, answer, info.Holder()) && answer->IsArray())
        info.GetReturnValue().Set(answer.As<v8::Array>());
}

void refuseWindow(v8::Local<v8::Object>, v8::AccessType, v8::Local<v8::Value>)
{
    auto* isolate = v8::Isolate::GetCurrent();
    v8::Local<v8::Value> answer;
    askGuard(isolate, "refuse", answer);
}

v8::Local<v8::ObjectTemplate> windowTemplate(v8::Isolate* isolate)
{
    auto result = globalTemplate(isolate);
    result->SetAccessCheckCallbackAndHandler([](v8::Local<v8::Context>, v8::Local<v8::Object>, v8::Local<v8::Value>) { return false; },
        v8::NamedPropertyHandlerConfiguration(
            [](v8::Local<v8::Name> key, const v8::PropertyCallbackInfo<v8::Value>& info) { return guardedRead(key, info); },
            [](v8::Local<v8::Name> key, v8::Local<v8::Value> value, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return guardedWrite(key, value, info); },
            [](v8::Local<v8::Name> key, const v8::PropertyCallbackInfo<v8::Integer>& info) { return guardedQuery(key, info); },
            nullptr,
            [](const v8::PropertyCallbackInfo<v8::Array>& info) { guardedNames("names", info); },
            nullptr,
            [](v8::Local<v8::Name> key, const v8::PropertyCallbackInfo<v8::Value>& info) { return guardedDescription(key, info); }),
        v8::IndexedPropertyHandlerConfiguration(
            [](u32 index, const v8::PropertyCallbackInfo<v8::Value>& info) { return guardedRead(indexValue(info.GetIsolate(), index), info); },
            [](u32 index, v8::Local<v8::Value> value, const v8::PropertyCallbackInfo<v8::Boolean>& info) { return guardedWrite(indexValue(info.GetIsolate(), index), value, info); },
            [](u32 index, const v8::PropertyCallbackInfo<v8::Integer>& info) { return guardedQuery(indexValue(info.GetIsolate(), index), info); },
            nullptr,
            [](const v8::PropertyCallbackInfo<v8::Array>& info) { guardedNames("indices", info); },
            nullptr,
            [](u32 index, const v8::PropertyCallbackInfo<v8::Value>& info) { return guardedDescription(indexValue(info.GetIsolate(), index), info); }));
    return result;
}

const char kDomExceptionSource[] = R"js((function () {
"use strict";
const codes = { IndexSizeError: 1, HierarchyRequestError: 3, WrongDocumentError: 4, InvalidCharacterError: 5, NoModificationAllowedError: 7,
    NotFoundError: 8, NotSupportedError: 9, InUseAttributeError: 10, InvalidStateError: 11, SyntaxError: 12, InvalidModificationError: 13,
    NamespaceError: 14, InvalidAccessError: 15, TypeMismatchError: 17, SecurityError: 18, NetworkError: 19, AbortError: 20,
    URLMismatchError: 21, QuotaExceededError: 22, TimeoutError: 23, InvalidNodeTypeError: 24, DataCloneError: 25 };
const legacy = ["INDEX_SIZE_ERR", "DOMSTRING_SIZE_ERR", "HIERARCHY_REQUEST_ERR", "WRONG_DOCUMENT_ERR", "INVALID_CHARACTER_ERR", "NO_DATA_ALLOWED_ERR",
    "NO_MODIFICATION_ALLOWED_ERR", "NOT_FOUND_ERR", "NOT_SUPPORTED_ERR", "INUSE_ATTRIBUTE_ERR", "INVALID_STATE_ERR", "SYNTAX_ERR",
    "INVALID_MODIFICATION_ERR", "NAMESPACE_ERR", "INVALID_ACCESS_ERR", "VALIDATION_ERR", "TYPE_MISMATCH_ERR", "SECURITY_ERR", "NETWORK_ERR",
    "ABORT_ERR", "URL_MISMATCH_ERR", "QUOTA_EXCEEDED_ERR", "TIMEOUT_ERR", "INVALID_NODE_TYPE_ERR", "DATA_CLONE_ERR"];
const capture = Error.captureStackTrace;
const define = Object.defineProperty;
class DOMException {
    #name;
    #message;
    constructor(message = "", name = "Error") {
        this.#message = `${message}`;
        this.#name = `${name}`;
        capture(this, DOMException);
    }
    get name() { return this.#name; }
    get message() { return this.#message; }
    get code() { return codes[this.#name] || 0; }
}
Object.setPrototypeOf(DOMException.prototype, Error.prototype);
for (const key of ["name", "message", "code"])
    define(DOMException.prototype, key, { enumerable: true });
define(DOMException.prototype, Symbol.toStringTag, { value: "DOMException", configurable: true });
for (let index = 0; index < legacy.length; ++index) {
    define(DOMException, legacy[index], { value: index + 1, enumerable: true });
    define(DOMException.prototype, legacy[index], { value: index + 1, enumerable: true });
}
return DOMException;
})())js";

void installDomException(Context* context)
{
    const Value constructor = evaluate(context, kDomExceptionSource, sizeof(kDomExceptionSource) - 1, "matterhorn:dom-exception", true);
    if (isException(constructor))
        return;
    context->domException.Reset(context->runtime->isolate, raw<v8::Function>(constructor.slot));
    defineValue(context, globalObject(context), "DOMException", constructor, kConfigurable | kWritable);
}

constexpr char kBase64Alphabet[] = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

bool latinText(Context* context, Value value, std::vector<u8>& output)
{
    auto* isolate = context->runtime->isolate;
    const Value text = toString(context, value);
    if (isException(text))
        return false;
    const auto string = raw<v8::String>(text.slot);
    if (!string->ContainsOnlyOneByte()) {
        throwDOMException(context, "InvalidCharacterError", "The string contains characters outside of the Latin1 range");
        return false;
    }
    output.resize(string->Length());
    string->WriteOneByte(isolate, 0, output.size(), output.data());
    return true;
}

Value latinString(Context* context, const std::vector<u8>& bytes)
{
    v8::Local<v8::String> result;
    if (!v8::String::NewFromOneByte(context->runtime->isolate, bytes.data(), v8::NewStringType::kNormal, bytes.size()).ToLocal(&result))
        return throwOutOfMemory(context);
    return handle(result);
}

Value encodeBase64(Context* context, Value, int count, Value* arguments)
{
    if (!count)
        return throwTypeError(context, "btoa requires an argument");
    std::vector<u8> bytes;
    if (!latinText(context, arguments[0], bytes))
        return kException;
    std::vector<u8> output;
    output.reserve((bytes.size() + 2) / 3 * 4);
    for (usize index = 0; index < bytes.size(); index += 3) {
        const usize left = bytes.size() - index;
        const u32 group = bytes[index] << 16 | (left > 1 ? bytes[index + 1] << 8 : 0) | (left > 2 ? bytes[index + 2] : 0);
        output.push_back(kBase64Alphabet[group >> 18]);
        output.push_back(kBase64Alphabet[group >> 12 & 63]);
        output.push_back(left > 1 ? kBase64Alphabet[group >> 6 & 63] : '=');
        output.push_back(left > 2 ? kBase64Alphabet[group & 63] : '=');
    }
    return latinString(context, output);
}

int base64Digit(u8 character)
{
    if (character >= 'A' && character <= 'Z')
        return character - 'A';
    if (character >= 'a' && character <= 'z')
        return character - 'a' + 26;
    if (character >= '0' && character <= '9')
        return character - '0' + 52;
    return character == '+' ? 62 : character == '/' ? 63 : -1;
}

Value decodeBase64(Context* context, Value, int count, Value* arguments)
{
    if (!count)
        return throwTypeError(context, "atob requires an argument");
    std::vector<u8> text;
    if (!latinText(context, arguments[0], text))
        return kException;
    usize length = 0;
    for (u8 character : text) {
        if (character != ' ' && character != '\t' && character != '\n' && character != '\f' && character != '\r')
            text[length++] = character;
    }
    if (length && length % 4 == 0 && text[length - 1] == '=')
        length -= text[length - 2] == '=' ? 2 : 1;
    bool valid = length % 4 != 1;
    std::vector<u8> output;
    output.reserve(length / 4 * 3 + 2);
    u32 bits = 0;
    for (usize index = 0; valid && index < length; ++index) {
        const int digit = base64Digit(text[index]);
        valid = digit >= 0;
        bits = bits << 6 | static_cast<u32>(digit);
        if (index % 4)
            output.push_back(static_cast<u8>(bits >> (6 - index % 4 * 2)));
    }
    if (!valid)
        return throwDOMException(context, "InvalidCharacterError", "The string is not correctly encoded");
    return latinString(context, output);
}

const char kLibrarySource[] =
#include "v8_library.inc"
    ;

void installLibrary(Context* context)
{
    const Value global = globalObject(context);
    defineValue(context, global, "btoa", newFunction(context, encodeBase64, "btoa", 1), kOpenProperty);
    defineValue(context, global, "atob", newFunction(context, decodeBase64, "atob", 1), kOpenProperty);
    const Value install = evaluate(context, kLibrarySource, sizeof(kLibrarySource) - 1, "matterhorn:library", true);
    if (isException(install))
        return;
    const Value natives[] = {
        newFunction(context, [](Context* context, Value, int count, Value* arguments) -> Value {
            if (count)
                enqueueMicrotask(context, arguments[0]);
            return kUndefined;
        }, "enqueue", 1),
        newFunction(context, [](Context*, Value, int count, Value* arguments) -> Value {
            return count && isError(arguments[0]) ? kTrue : kFalse;
        }, "isError", 1),
    };
    call(context, install, kUndefined, 2, natives);
}

class CloneWriter final : public v8::ValueSerializer::Delegate {
public:
    explicit CloneWriter(Context* context)
        : m_context(context)
    {
    }
    void ThrowDataCloneError(v8::Local<v8::String> message) override
    {
        v8::String::Utf8Value text(m_context->runtime->isolate, message);
        throwDOMException(m_context, "DataCloneError", "%s", *text ? *text : "Unable to clone the value");
        m_context->runtime->isolate->ThrowException(takeError(m_context->runtime));
    }

private:
    Context* m_context;
};

bool isAscii(const char* data, usize length)
{
    u8 bits = 0;
    for (usize index = 0; index < length; ++index)
        bits |= static_cast<u8>(data[index]);
    return bits < 0x80;
}

class StaticText final : public v8::String::ExternalOneByteStringResource {
public:
    StaticText(const char* text, usize length)
        : m_text(text)
        , m_length(length)
    {
    }
    const char* data() const override { return m_text; }
    size_t length() const override { return m_length; }

private:
    const char* m_text;
    usize m_length;
};

bool hasSurrogates(const char* data, usize length)
{
    for (usize index = 0; index + 2 < length; ++index) {
        if (static_cast<u8>(data[index]) == 0xed && static_cast<u8>(data[index + 1]) >= 0xa0)
            return true;
    }
    return false;
}

v8::MaybeLocal<v8::String> stringWithSurrogates(v8::Isolate* isolate, const char* data, usize length)
{
    std::vector<u16> units;
    const auto* bytes = reinterpret_cast<const u8*>(data);
    for (usize index = 0; index < length;) {
        const u8 lead = bytes[index];
        const int extra = lead < 0x80 ? 0 : lead >= 0xf0 ? 3 : lead >= 0xe0 ? 2 : lead >= 0xc0 ? 1 : -1;
        if (extra < 0 || index + extra >= length) {
            units.push_back(0xfffd);
            ++index;
            continue;
        }
        u32 code = extra ? lead & (0x3f >> extra) : lead;
        for (int step = 1; step <= extra; ++step)
            code = code << 6 | (bytes[index + step] & 0x3f);
        index += extra + 1;
        if (code >= 0x10000) {
            units.push_back(static_cast<u16>(0xd7c0 + (code >> 10)));
            units.push_back(static_cast<u16>(0xdc00 | (code & 0x3ff)));
        } else {
            units.push_back(static_cast<u16>(code));
        }
    }
    return v8::String::NewFromTwoByte(isolate, units.data(), v8::NewStringType::kNormal, static_cast<int>(units.size()));
}

v8::MaybeLocal<v8::String> makeString(v8::Isolate* isolate, const char* data, usize length, v8::NewStringType type = v8::NewStringType::kNormal)
{
    if (isAscii(data, length))
        return v8::String::NewFromOneByte(isolate, reinterpret_cast<const u8*>(data), type, static_cast<int>(length));
    if (hasSurrogates(data, length))
        return stringWithSurrogates(isolate, data, length);
    return v8::String::NewFromUtf8(isolate, data, type, static_cast<int>(length));
}

v8::MaybeLocal<v8::String> stringOf(Context* context, Value value)
{
    if (value.isHandle()) {
        const auto text = raw<v8::Value>(value.slot);
        if (text->IsString())
            return text.As<v8::String>();
    }
    Runtime* runtime = context->runtime;
    Entered entered(context);
    v8::TryCatch attempt(runtime->isolate);
    v8::Local<v8::String> text;
    if (isException(value) || !local(runtime, value)->ToString(local(context)).ToLocal(&text)) {
        keep(runtime, attempt);
        return {};
    }
    return text;
}

template <typename Function> auto guarded(Context* context, Function&& function)
{
    Entered entered(context);
    v8::TryCatch attempt(context->runtime->isolate);
    auto result = function(context->runtime->isolate, local(context));
    if (attempt.HasCaught())
        keep(context->runtime, attempt);
    return result;
}

int status(v8::Maybe<bool> result)
{
    return result.IsNothing() ? -1 : result.FromJust();
}

Value typeErrorValue(Context* context, const char* message)
{
    return throwTypeError(context, "%s", message);
}

}

Value localize(uptr slot)
{
    return handle(v8::Local<v8::Value>::New(current()->isolate, raw<v8::Value>(slot)));
}

void Global::set(Value value)
{
    if (!value.isHandle()) {
        reset();
        m_slot = value.slot;
        return;
    }
    v8::Persistent<v8::Value> persistent(current()->isolate, raw<v8::Value>(value.slot));
    reset();
    m_slot = reinterpret_cast<uptr&>(persistent);
}

void Weak::set(Value value)
{
    auto& persistent = reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot);
    persistent.Reset(current()->isolate, object(value));
    persistent.SetWeak();
}

Weak::~Weak()
{
    if (m_slot)
        reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot).Reset();
}

void Global::release()
{
    v8::Persistent<v8::Value> persistent;
    reinterpret_cast<uptr&>(persistent) = m_slot;
    persistent.Reset();
}

Scope::Scope(Context* context)
{
    if (context)
        open(context->runtime, context);
}

Scope::Scope(Runtime* runtime)
{
    open(runtime, nullptr);
}

void Scope::open(Runtime* runtime, Context* context)
{
    static_assert(sizeof(v8::HandleScope) <= sizeof(m_handles));
    struct Placed {
        void* operator new(size_t, void* where) { return where; }
        explicit Placed(v8::Isolate* isolate)
            : scope(isolate)
        {
        }
        v8::HandleScope scope;
    };
    m_runtime = runtime;
    setCurrent(runtime);
    if (!runtime->depth++)
        runtime->isolate->Enter();
    new (m_handles) Placed(runtime->isolate);
    m_previous = runtime->entered;
    m_entered = context && context != runtime->entered ? context : nullptr;
    if (m_entered) {
        local(context)->Enter();
        runtime->entered = context;
    }
}

Scope::~Scope()
{
    if (!m_runtime)
        return;
    if (m_entered) {
        local(m_entered)->Exit();
        m_runtime->entered = m_previous;
    }
    reinterpret_cast<v8::HandleScope*>(m_handles)->~HandleScope();
    if (!--m_runtime->depth) {
        if (m_runtime->dead)
            finalizeDead(m_runtime);
        m_runtime->isolate->Exit();
    }
}

Runtime* newRuntime(const RuntimeOptions& options)
{
#if defined(__arm__)
    asm volatile("vmsr fpscr, %0" : : "r"(0));
#endif
    pthread_once(&once, &initialize);
    if (!options.worker && !engineThread)
        engineThread = platform::currentThread();
    auto* runtime = new Runtime {};
    runtime->opaque = options.opaque;
    runtime->allocator.reset(new BufferAllocator);
    v8::Isolate::CreateParams parameters;
    parameters.array_buffer_allocator = runtime->allocator.get();
    if (options.heapLimit) {
        parameters.constraints.ConfigureDefaultsFromHeapSize(0, options.heapLimit);
        if (!options.worker)
            parameters.constraints.set_max_young_generation_size_in_bytes(kStandardYoungGeneration);
    }
#if defined(__APPLE__) && defined(__LP64__)
    const usize codeRange = options.worker ? kWorkerCodeRange : kPageCodeRange;
    parameters.constraints.set_code_range_size_in_bytes(generatesCode ? codeRange : 0);
#endif
    if (options.stackSize)
        parameters.constraints.set_stack_limit(reinterpret_cast<uint32_t*>(reinterpret_cast<uptr>(__builtin_frame_address(0)) - options.stackSize));
    runtime->isolate = v8::Isolate::New(parameters);
    runtime->isolate->SetData(0, runtime);
    runtime->isolate->AddNearHeapLimitCallback(&heapNearlyFull, runtime);
    runtime->isolate->AutomaticallyRestoreInitialHeapLimit(kRestoredHeapShare);
    runtime->isolate->SetMicrotasksPolicy(v8::MicrotasksPolicy::kExplicit);
    runtime->isolate->AddGCPrologueCallback(&beginMarking, nullptr, v8::kGCTypeIncrementalMarking);
    runtime->isolate->AddGCPrologueCallback(&beginCollection, nullptr, v8::kGCTypeMarkSweepCompact);
    runtime->isolate->AddGCPrologueCallback(&beginYoungCollection, nullptr, v8::kGCTypeScavenge);
    runtime->isolate->AddGCEpilogueCallback(&endYoungCollection, nullptr, v8::kGCTypeScavenge);
    runtime->isolate->SetPromiseRejectCallback(&rejected);
    runtime->isolate->SetHostImportModuleDynamicallyCallback(&importModule);
    runtime->isolate->SetHostInitializeImportMetaObjectCallback(&prepareMeta);
    runtime->isolate->SetCaptureStackTraceForUncaughtExceptions(false);
    runtime->ticker = std::make_unique<Ticker>(runtime->isolate, &interrupted);
    setCurrent(runtime);
    return runtime;
}

void freeRuntime(Runtime* runtime)
{
    runtime->ticker.reset();
    {
        Scope scope(runtime);
        for (auto& entry : runtime->natives)
            entry.functionTemplate.Reset();
        for (auto* record : runtime->classes)
            record->constructor.Reset();
        runtime->windowGuard.Reset();
        runtime->exception.Reset();
        runtime->builtins.clear();
        for (Context* context : runtime->retired)
            delete context;
        runtime->retired.clear();
        while (ObjectHolder* holder = runtime->holders) {
            runtime->holders = holder->next;
            holder->object.Reset();
            if (holder->opaque)
                holder->record->definition.finalize(runtime, holder->opaque);
            delete holder;
        }
        finalizeDead(runtime);
    }
    runtime->isolate->Dispose();
    for (auto* record : runtime->classes)
        delete record;
    if (current() == runtime)
        setCurrent(nullptr);
    delete runtime;
}

void* runtimeOpaque(Runtime* runtime) { return runtime->opaque; }
Runtime* runtimeOf(Context* context) { return context->runtime; }

void setCollectionHook(Runtime* runtime, CollectionHook hook, void* opaque)
{
    runtime->collectionHook = hook;
    runtime->collectionOpaque = opaque;
}

void setInterruptHandler(Runtime* runtime, int (*callback)(Runtime*, void*), void* opaque)
{
    runtime->interrupt = callback;
    runtime->interruptOpaque = opaque;
}

void beginInterrupts(Runtime* runtime) { runtime->ticker->begin(); }
void endInterrupts(Runtime* runtime) { runtime->ticker->end(); }
void setExhaustionHandler(Runtime* runtime, void (*callback)(void*), void* opaque)
{
    runtime->exhaustion = callback;
    runtime->exhaustionOpaque = opaque;
}
void requestInterrupt(Runtime* runtime) { runtime->isolate->RequestInterrupt(&interrupted, nullptr); }
void setRejectionTracker(Runtime* runtime, void (*callback)(Context*, Value, Value, bool)) { runtime->rejection = callback; }
void setModuleLoader(Runtime* runtime, const ModuleLoader& loader) { runtime->loader = loader; }

void runGarbageCollector(Runtime* runtime)
{
    Scope scope(runtime);
    runtime->isolate->LowMemoryNotification();
}

bool collectClosedPage(Runtime* runtime)
{
    Scope scope(runtime);
    access::cancelConcurrentCompilation(runtime->isolate);
    for (int pass = 0; pass < kReclaimPasses; ++pass)
        access::collectKeepingScripts(runtime->isolate);
    v8::HeapStatistics statistics;
    runtime->isolate->GetHeapStatistics(&statistics);
    platform::trace::event("js.heap", platform::trace::navigation(), "used_kib=%zu external_kib=%zu committed_kib=%zu contexts=%zu detached=%zu",
        statistics.used_heap_size() >> 10, static_cast<usize>(statistics.external_memory()) >> 10, statistics.total_physical_size() >> 10,
        statistics.number_of_native_contexts(), statistics.number_of_detached_contexts());
    const usize size = heapSize(runtime);
    if (size < runtime->occupiedHeap)
        runtime->occupiedHeap = size;
    if (size <= std::max(kRetainedHeapLimit, runtime->occupiedHeap) + kRetainedHeapGrowth)
        return true;
    lowMemory(runtime);
    runtime->occupiedHeap = heapSize(runtime);
    return false;
}

void requestCollection(Runtime* runtime, bool complete)
{
    __atomic_store_n(&runtime->restrainedUntil, platform::monotonicMilliseconds() + kRestraintTime, __ATOMIC_RELAXED);
    runtime->isolate->MemoryPressureNotification(complete ? v8::MemoryPressureLevel::kCritical : v8::MemoryPressureLevel::kModerate);
}

void lowMemory(Runtime* runtime)
{
    Scope scope(runtime);
    access::discardCompiledScripts(runtime->isolate);
    access::releaseCompilerMemory();
    for (int pass = 0; pass < kReclaimPasses; ++pass)
        runtime->isolate->MemoryPressureNotification(v8::MemoryPressureLevel::kCritical);
}

u32 collectionCount(Runtime* runtime) { return runtime->collections; }

usize heapSize(Runtime* runtime)
{
    v8::HeapStatistics statistics;
    runtime->isolate->GetHeapStatistics(&statistics);
    return statistics.used_heap_size() + statistics.external_memory();
}

void adjustNodeMemory(Runtime* runtime, i64 change)
{
    Scope scope(runtime);
    runtime->isolate->AdjustAmountOfExternalAllocatedMemory(change);
}

void runMicrotasks(Runtime* runtime)
{
    Scope scope(runtime);
    runtime->isolate->PerformMicrotaskCheckpoint();
}

bool hasPendingJobs(Runtime* runtime) { return access::hasMicrotasks(runtime->isolate); }

void pumpPlatform(Runtime* runtime)
{
    Scope scope(runtime);
    for (int count = 0; count < 8 && v8::platform::PumpMessageLoop(platform, runtime->isolate); ++count) { }
}

bool isRunningScript(Runtime* runtime)
{
    return access::isRunningScript(runtime->isolate);
}

int captureStack(Runtime* runtime, StackFrame* frames, int limit)
{
    v8::HandleScope scope(runtime->isolate);
    const auto trace = v8::StackTrace::CurrentStackTrace(runtime->isolate, limit);
    const int count = trace->GetFrameCount();
    for (int index = 0; index < count; ++index) {
        const auto frame = trace->GetFrame(runtime->isolate, index);
        v8::String::Utf8Value function(runtime->isolate, frame->GetFunctionName());
        v8::String::Utf8Value script(runtime->isolate, frame->GetScriptName());
        StackFrame& output = frames[index];
        snprintf(output.function, sizeof(output.function), "%s", *function ? *function : "");
        snprintf(output.location, sizeof(output.location), "%s:%d", *script ? *script : "", frame->GetLineNumber());
        u64 identity = 1469598103934665603ull;
        for (const char* text : { static_cast<const char*>(output.function), static_cast<const char*>(*script ? *script : "") })
            for (; *text; ++text)
                identity = (identity ^ static_cast<u8>(*text)) * 1099511628211ull;
        output.identity = identity;
    }
    return count;
}

static void restartLoadMode(v8::Isolate* isolate)
{
    isolate->SetIsLoading(true);
}

static Context* adoptContext(Runtime* runtime, void* opaque, v8::Local<v8::Context> created, v8::Local<v8::Value> origin)
{
    auto* isolate = runtime->isolate;
    if (created.IsEmpty())
        return nullptr;
    auto* context = new Context {};
    context->runtime = runtime;
    context->opaque = opaque;
    context->handle.Reset(isolate, created);
    access::setContextPointer(created, kContextField, context);
    created->SetSecurityToken(origin);
    Scope inside(context);
    installDomException(context);
    installLibrary(context);
    return context;
}

Context* newContext(Runtime* runtime, void* opaque)
{
    Scope scope(runtime);
    auto* isolate = runtime->isolate;
    restartLoadMode(isolate);
    return adoptContext(runtime, opaque, v8::Context::New(isolate, nullptr, globalTemplate(isolate)), v8::Undefined(isolate));
}

bool keepsWindows() { return true; }

static void detachWindow(v8::Local<v8::Context> context)
{
    const auto origin = context->GetSecurityToken();
    context->DetachGlobal();
    context->SetSecurityToken(origin);
}

void releaseWindow(Context* context)
{
    Scope scope(context);
    auto* isolate = context->runtime->isolate;
    const auto owner = local(context);
    const v8::Local<v8::Value> window = owner->Global();
    v8::Local<v8::Context> holder;
    if (!window.As<v8::Object>()->GetCreationContext(isolate).ToLocal(&holder) || holder != owner)
        return;
    detachWindow(owner);
    (void)v8::Context::NewRemoteContext(isolate, windowTemplate(isolate), window);
}

Context* newWindowContext(Runtime* runtime, void* opaque, Value window, StringView origin)
{
    Scope scope(runtime);
    auto* isolate = runtime->isolate;
    restartLoadMode(isolate);
    v8::MaybeLocal<v8::Value> kept;
    if (isWindow(window)) {
        const auto object = raw<v8::Object>(window.slot);
        v8::Local<v8::Context> former;
        if (object->GetCreationContext(isolate).ToLocal(&former))
            detachWindow(former);
        kept = object;
    }
    const auto created = v8::Context::New(isolate, nullptr, windowTemplate(isolate), kept);
    v8::Local<v8::Value> mark = v8::Symbol::New(isolate);
    if (!origin.isEmpty())
        mark = v8::String::NewFromUtf8(isolate, origin.data(), v8::NewStringType::kInternalized, static_cast<int>(origin.length())).ToLocalChecked();
    return adoptContext(runtime, opaque, created, mark);
}

Value newWindow(Runtime* runtime)
{
    v8::Local<v8::Object> created;
    return v8::Context::NewRemoteContext(runtime->isolate, windowTemplate(runtime->isolate)).ToLocal(&created) ? handle(created) : kUndefined;
}

bool isWindow(Value value) { return value.isHandle() && access::isWindow(raw<v8::Value>(value.slot)); }
bool canAccessWindow(Context* context, Value window) { return isWindow(window) && access::canAccessWindow(local(context), raw<v8::Object>(window.slot)); }

void setWindowGuard(Runtime* runtime, Value guard)
{
    runtime->windowGuard.Reset(runtime->isolate, object(guard));
    runtime->isolate->SetFailedAccessCheckCallbackFunction(&refuseWindow);
}

void fixPrototype(Value value) { access::fixPrototype(object(value)); }

void freeContext(Context* context)
{
    Scope scope(context->runtime);
    context->opaque = nullptr;
    discardMicrotasks(context);
    context->indexedLookup.Reset();
    context->domException.Reset();
    memset(context->recentConstructors, 0, sizeof(context->recentConstructors));
    context->constructors.clear();
    context->classPrototypes.clear();
    for (auto& entry : context->modules)
        free(entry.second.name);
    context->modules.clear();
    context->valueModules.clear();
    context->weak.Reset(context->runtime->isolate, context->handle);
    context->runtime->retired.insert(context);
    context->weak.SetWeak(context, &contextCollected, v8::WeakCallbackType::kParameter);
    context->handle.Reset();
}

void discardMicrotasks(Context* context) { access::discardMicrotasks(local(context)); }

void* contextOpaque(Context* context) { return context ? context->opaque : nullptr; }

Context* callingContext(Context* context, Context* skip)
{
    const auto found = access::callingContext(context->runtime->isolate, skip ? local(skip) : v8::Local<v8::Context>());
    return found.IsEmpty() ? nullptr : contextFor(found);
}

Context* entryContext(Context* context)
{
    const auto found = access::entryContext(context->runtime->isolate);
    return found.IsEmpty() ? nullptr : contextFor(found);
}

Context* creationContext(Context* context, Value object)
{
    const auto value = local(context->runtime, object);
    v8::Local<v8::Context> created;
    return value->IsObject() && value.As<v8::Object>()->GetCreationContext(context->runtime->isolate).ToLocal(&created) ? contextFor(created) : nullptr;
}

Value globalObject(Context* context) { return handle(local(context)->Global()); }
void setIndexedGlobalLookup(Context* context, Value lookup) { context->indexedLookup.Reset(context->runtime->isolate, local(context->runtime, lookup)); }

ClassId newClass(Runtime* runtime, const ClassDefinition& definition)
{
    Scope scope(runtime);
    auto* record = new ClassRecord { definition, static_cast<ClassId>(runtime->classes.size() + 1), {} };
    const auto constructor = v8::FunctionTemplate::New(runtime->isolate);
    constructor->SetClassName(name(runtime->isolate, definition.name));
    const auto instance = constructor->InstanceTemplate();
    instance->SetInternalFieldCount(kFirstSlot + definition.slots);
    if (definition.exotic)
        installExotic(runtime->isolate, instance, *definition.exotic);
    record->constructor.Reset(runtime->isolate, constructor);
    runtime->classes.push_back(record);
    return record->id;
}

void setClassPrototype(Context* context, ClassId id, Value prototype)
{
    if (context->classPrototypes.size() <= id)
        context->classPrototypes.resize(id + 1);
    context->classPrototypes[id].Reset(context->runtime->isolate, object(prototype));
}

Value newObjectClass(Context* context, ClassId id)
{
    Value prototype = kNull;
    if (id < context->classPrototypes.size() && !context->classPrototypes[id].IsEmpty())
        prototype = handle(context->classPrototypes[id].Get(context->runtime->isolate));
    else
        prototype = prototypeOf(context, newObject(context));
    return newObjectOfClass(context, prototype, id);
}

static Value initialized(v8::Isolate* isolate, v8::Local<v8::Object> created, ClassRecord* record, void* opaque)
{
    static_assert(kOpaqueField == 0 && kRecordField == 1 && kHolderField == 2);
    void* const fields[] = { opaque, record, nullptr };
    access::setInternalPointers(isolate, created, 3, fields);
    const Value value = handle(created);
    if (opaque && record->definition.finalize)
        setOpaque(value, opaque);
    return value;
}

static ConstructorRecord*& recentConstructor(Context* context, v8::Local<v8::Object> prototype, ClassId id)
{
    const u32 address = static_cast<u32>(*reinterpret_cast<const uptr*>(slotOf(prototype)) >> 2);
    return context->recentConstructors[(address * 0x9e3779b1u ^ id * 0x85ebca6bu) >> kRecentConstructorShift];
}

static ConstructorRecord* constructorRecord(Context* context, v8::Local<v8::Object> target, ClassId id)
{
    Runtime* runtime = context->runtime;
    auto* isolate = runtime->isolate;
    const ClassRecord* record = runtime->classes[id - 1];
    const int hash = target.IsEmpty() ? 0 : target->GetIdentityHash();
    const auto range = context->constructors.equal_range(hash);
    for (auto entry = range.first; entry != range.second; ++entry) {
        if (entry->second.classId == id && (target.IsEmpty() ? entry->second.prototype.IsEmpty() : entry->second.prototype == target))
            return &entry->second;
    }
    v8::Local<v8::Function> constructor;
    const auto created = v8::FunctionTemplate::New(isolate);
    created->SetClassName(name(isolate, record->definition.name));
    const auto instance = created->InstanceTemplate();
    instance->SetInternalFieldCount(kFirstSlot + record->definition.slots);
    if (record->definition.exotic)
        installExotic(isolate, instance, *record->definition.exotic);
    if (!created->GetFunction(local(context)).ToLocal(&constructor))
        return nullptr;
    if (!target.IsEmpty() && constructor->Set(local(context), name(isolate, "prototype"), target).IsNothing())
        return nullptr;
    ConstructorRecord entry;
    if (!target.IsEmpty())
        entry.prototype.Reset(isolate, target);
    entry.constructor.Reset(isolate, constructor);
    entry.classId = id;
    return &context->constructors.emplace(hash, std::move(entry))->second;
}

Value newObjectOfClass(Context* context, Value prototype, ClassId id, void* opaque)
{
    Runtime* runtime = context->runtime;
    auto* isolate = runtime->isolate;
    ClassRecord* record = runtime->classes[id - 1];
    const auto target = object(prototype);
    if (!target.IsEmpty()) {
        const ConstructorRecord* recent = recentConstructor(context, target, id);
        if (recent && recent->classId == id && recent->prototype == target) {
            const auto created = access::fastInstance(isolate, reinterpret_cast<const v8::Local<v8::Function>&>(recent->constructor));
            if (!created.IsEmpty())
                return initialized(isolate, created, record, opaque);
        }
    }
    Entered entered(context);
    v8::TryCatch attempt(isolate);
    ConstructorRecord* used = constructorRecord(context, target, id);
    if (!used)
        return keep(runtime, attempt);
    const auto& constructor = reinterpret_cast<const v8::Local<v8::Function>&>(used->constructor);
    if (!target.IsEmpty()) {
        recentConstructor(context, target, id) = used;
        const auto created = access::fastInstance(isolate, constructor);
        if (!created.IsEmpty())
            return initialized(isolate, created, record, opaque);
    }
    v8::Local<v8::Object> result;
    if (!constructor->NewInstance(local(context)).ToLocal(&result))
        return keep(runtime, attempt);
    if (target.IsEmpty() && result->SetPrototype(local(context), v8::Null(isolate)).IsNothing())
        return keep(runtime, attempt);
    return initialized(isolate, result, record, opaque);
}

bool ObjectKind::set(Context* context, Value prototype, ClassId id)
{
    const auto target = object(prototype);
    ConstructorRecord* recent = target.IsEmpty() ? nullptr : recentConstructor(context, target, id);
    if (recent && recent->classId == id && recent->prototype == target) {
        m_record = recent;
        return true;
    }
    Entered entered(context);
    v8::TryCatch attempt(context->runtime->isolate);
    ConstructorRecord* found = constructorRecord(context, target, id);
    if (!found) {
        keep(context->runtime, attempt);
        return false;
    }
    if (!target.IsEmpty())
        recentConstructor(context, target, id) = found;
    m_record = found;
    return true;
}

void ObjectKind::reset() { m_record = nullptr; }

Value ObjectKind::create(Context* context, void* opaque, Anchor& anchor) const
{
    const auto* known = static_cast<const ConstructorRecord*>(m_record);
    Runtime* runtime = context->runtime;
    ClassRecord* record = runtime->classes[known->classId - 1];
    if (!record->definition.finalize && !known->prototype.IsEmpty()) {
        static_assert(kOpaqueField == 0 && kRecordField == 1 && kHolderField == 2);
        void* const fields[] = { opaque, record, nullptr };
        const auto created = access::anchoredInstance(runtime->isolate, reinterpret_cast<const v8::Local<v8::Function>&>(known->constructor), 3, fields, anchor.m_slot);
        if (!created.IsEmpty())
            return handle(created);
    }
    const Value prototype = known->prototype.IsEmpty() ? kNull : handle(known->prototype.Get(runtime->isolate));
    const Value created = newObjectOfClass(context, prototype, known->classId, opaque);
    if (!isException(created))
        anchor.set(created);
    return created;
}

static ClassRecord* recordOf(v8::Local<v8::Object> target)
{
    if (target.IsEmpty() || target->InternalFieldCount() < kFirstSlot)
        return nullptr;
    return static_cast<ClassRecord*>(access::internalPointer(target, kRecordField));
}

void setOpaque(Value value, void* opaque)
{
    const auto target = object(value);
    ClassRecord* record = recordOf(target);
    if (!record)
        return;
    access::setInternalPointer(target, kOpaqueField, opaque);
    if (!record->definition.finalize)
        return;
    auto* holder = static_cast<ObjectHolder*>(access::internalPointer(target, kHolderField));
    if (holder) {
        holder->opaque = opaque;
        return;
    }
    auto* isolate = v8::Isolate::GetCurrent();
    Runtime* runtime = runtimeFor(isolate);
    holder = new ObjectHolder { runtime, record, opaque, {}, nullptr, runtime->holders };
    if (runtime->holders)
        runtime->holders->previous = holder;
    runtime->holders = holder;
    holder->object.Reset(isolate, target);
    holder->object.SetWeak(holder, &collected, v8::WeakCallbackType::kParameter);
    access::setInternalPointer(target, kHolderField, holder);
}

void* opaque(Value value, ClassId id)
{
    void* record = nullptr;
    void* found = nullptr;
    if (!value.isHandle() || !access::internalPointers(raw<v8::Value>(value.slot), kFirstSlot, kRecordField, &record, kOpaqueField, &found))
        return nullptr;
    const auto* known = static_cast<ClassRecord*>(record);
    return known && (known->id == id || known->definition.family == id) ? found : nullptr;
}

void* opaqueOrThrow(Context* context, Value value, ClassId id)
{
    if (void* found = opaque(value, id))
        return found;
    throwTypeError(context, "%s object expected", context->runtime->classes[id - 1]->definition.name);
    return nullptr;
}

void setSlot(Value target, u32 index, Value value)
{
    const auto receiver = object(target);
    receiver->SetInternalField(kFirstSlot + static_cast<int>(index), local(v8::Isolate::GetCurrent(), value));
}

Value slot(Value target, u32 index)
{
    return handle(object(target)->GetInternalField(kFirstSlot + static_cast<int>(index)));
}

void Anchor::set(Value value)
{
    reset();
    v8::Persistent<v8::Object> persistent(current()->isolate, object(value));
    m_slot = reinterpret_cast<uptr&>(persistent);
}

void Anchor::hold()
{
    if (!m_owner)
        return;
    reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot).ClearWeak();
    m_owner = nullptr;
}

void Anchor::allowCollection(void* owner, void (*callback)(Runtime*, void*))
{
    if (m_owner == owner)
        return;
    m_owner = owner;
    m_collected = callback;
    reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot).SetWeak(this, [](const v8::WeakCallbackInfo<Anchor>& info) {
        Anchor* anchor = info.GetParameter();
        void* owner = anchor->m_owner;
        auto* callback = anchor->m_collected;
        anchor->reset();
        callback(runtimeFor(info.GetIsolate()), owner);
    }, v8::WeakCallbackType::kParameter);
}

void Anchor::allowExpiry()
{
    if (m_owner == this)
        return;
    m_owner = this;
    reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot).SetWeak();
}

bool Anchor::isUntouched(uptr& untouchedShape) const
{
    return access::isUntouched(reinterpret_cast<const v8::Local<v8::Object>&>(m_slot), untouchedShape);
}

void Anchor::reset()
{
    if (m_slot)
        reinterpret_cast<v8::Persistent<v8::Object>&>(m_slot).Reset();
    m_slot = 0;
    m_owner = nullptr;
}

Value newInt32(Context* context, i32 value) { return handle(v8::Integer::New(context->runtime->isolate, value)); }
Value newUint32(Context* context, u32 value) { return handle(v8::Integer::NewFromUnsigned(context->runtime->isolate, value)); }
Value newInt64(Context* context, i64 value) { return newFloat64(context, static_cast<double>(value)); }
Value newFloat64(Context* context, double value) { return handle(v8::Number::New(context->runtime->isolate, value)); }
Value newBigInt64(Context* context, i64 value) { return handle(v8::BigInt::New(context->runtime->isolate, value)); }
Value newBigUint64(Context* context, u64 value) { return handle(v8::BigInt::NewFromUnsigned(context->runtime->isolate, value)); }

Value newString(Context* context, const char* text) { return newStringLen(context, text, strlen(text)); }

Value newStringLen(Context* context, const char* data, usize length)
{
    if (!length)
        return handle(v8::String::Empty(context->runtime->isolate));
    if (length > static_cast<usize>(v8::String::kMaxLength))
        return throwOutOfMemory(context);
    v8::Local<v8::String> result;
    if (makeString(context->runtime->isolate, data, length).ToLocal(&result))
        return handle(result);
    return throwOutOfMemory(context);
}

Value newStringUtf16(Context* context, const u16* data, usize length)
{
    v8::Local<v8::String> result;
    if (!length)
        return handle(v8::String::Empty(context->runtime->isolate));
    if (v8::String::NewFromTwoByte(context->runtime->isolate, data, v8::NewStringType::kNormal, static_cast<int>(length)).ToLocal(&result))
        return handle(result);
    return throwOutOfMemory(context);
}

Value newSymbol(Context* context, const char* description)
{
    auto* isolate = context->runtime->isolate;
    if (!strcmp(description, "Symbol.toStringTag"))
        return handle(v8::Symbol::GetToStringTag(isolate));
    return handle(v8::Symbol::New(isolate, name(isolate, description)));
}

Value newPrivateSymbol(Context* context, const char* description)
{
    auto* isolate = context->runtime->isolate;
    return handle(v8::Private::New(isolate, name(isolate, description)));
}

Value newObject(Context* context)
{
    Entered entered(context);
    return handle(v8::Object::New(context->runtime->isolate));
}

Value newObjectProto(Context* context, Value prototype)
{
    Entered entered(context);
    auto* isolate = context->runtime->isolate;
    return handle(v8::Object::New(isolate, local(isolate, prototype), nullptr, nullptr, 0));
}

Value newArray(Context* context)
{
    Entered entered(context);
    return handle(v8::Array::New(context->runtime->isolate));
}

Value newArrayFrom(Context* context, int count, const Value* values)
{
    Entered entered(context);
    auto* isolate = context->runtime->isolate;
    v8::Local<v8::Value> inlined[16];
    std::vector<v8::Local<v8::Value>> large;
    auto* elements = inlined;
    if (count > 16) {
        large.resize(count);
        elements = large.data();
    }
    for (int index = 0; index < count; ++index) {
        if (isException(values[index]))
            return kException;
        elements[index] = local(isolate, values[index]);
    }
    return handle(v8::Array::New(isolate, elements, count));
}

Value newError(Context* context)
{
    Entered entered(context);
    return handle(v8::Exception::Error(v8::String::Empty(context->runtime->isolate)));
}

Value newArrayBufferCopy(Context* context, const u8* bytes, usize length)
{
    Entered entered(context);
    const auto buffer = v8::ArrayBuffer::New(context->runtime->isolate, length);
    if (length)
        memcpy(buffer->Data(), bytes, length);
    return handle(buffer);
}

Value newArrayBuffer(Context* context, u8* bytes, usize length, void (*release)(void*, void*), void* opaque, bool shared)
{
    struct Release {
        void (*function)(void*, void*);
        void* opaque;
    };
    Entered entered(context);
    const auto deleter = [](void* data, size_t, void* closure) {
        auto* target = static_cast<Release*>(closure);
        if (target->function)
            target->function(target->opaque, data);
        delete target;
    };
    auto* closure = new Release { release, opaque };
    if (shared)
        return handle(v8::SharedArrayBuffer::New(context->runtime->isolate, v8::SharedArrayBuffer::NewBackingStore(bytes, length, deleter, closure)));
    auto store = v8::ArrayBuffer::NewBackingStore(bytes, length, deleter, closure);
    return handle(v8::ArrayBuffer::New(context->runtime->isolate, std::move(store)));
}

Value newUint8ArrayCopy(Context* context, const u8* bytes, usize length)
{
    Entered entered(context);
    const Value buffer = newArrayBufferCopy(context, bytes, length);
    return handle(v8::Uint8Array::New(raw<v8::ArrayBuffer>(buffer.slot), 0, length));
}

Value newSettledPromise(Context* context, bool rejected, Value value)
{
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> Value {
        v8::Local<v8::Promise::Resolver> resolver;
        if (!v8::Promise::Resolver::New(scope).ToLocal(&resolver))
            return kException;
        const auto settled = local(isolate, value);
        if (rejected ? resolver->Reject(scope, settled).IsNothing() : resolver->Resolve(scope, settled).IsNothing())
            return kException;
        return handle(resolver->GetPromise());
    });
}

Value newWindowProxy(Context* context, Value, Value handler)
{
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> Value {
        const auto shape = v8::ObjectTemplate::New(isolate);
        shape->SetInternalFieldCount(kWindowProxyFields);
        v8::Local<v8::Object> target;
        if (!shape->NewInstance(scope).ToLocal(&target))
            return kException;
        return handle(v8::Proxy::New(scope, target, object(handler)));
    });
}

Value newFunction(Context* context, NativeFunction function, const char* label, int length)
{
    return makeFunction(context, NativeEntry::Kind::Plain, reinterpret_cast<void*>(function), label, length, 0);
}

Value newConstructor(Context* context, NativeFunction function, const char* label, int length)
{
    return makeFunction(context, NativeEntry::Kind::Constructor, reinterpret_cast<void*>(function), label, length, 0);
}

Value newFunctionMagic(Context* context, NativeMagicFunction function, const char* label, int length, int magic)
{
    return makeFunction(context, NativeEntry::Kind::Magic, reinterpret_cast<void*>(function), label, length, magic);
}

Value newGetter(Context* context, NativeGetter function, const char* label)
{
    return makeFunction(context, NativeEntry::Kind::Getter, reinterpret_cast<void*>(function), label, 0, 0);
}

Value newGetterMagic(Context* context, NativeMagicGetter function, const char* label, int magic)
{
    return makeFunction(context, NativeEntry::Kind::MagicGetter, reinterpret_cast<void*>(function), label, 0, magic);
}

Value newSetterMagic(Context* context, NativeMagicSetter function, const char* label, int magic)
{
    return makeFunction(context, NativeEntry::Kind::MagicSetter, reinterpret_cast<void*>(function), label, 1, magic);
}

Value newFunctionData(Context* context, NativeDataFunction function, const char* label, int length, int magic, int count, const Value* data)
{
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> Value {
        v8::Local<v8::Value> values[7] { v8::External::New(isolate, reinterpret_cast<void*>(function), v8::kExternalPointerTypeTagDefault), v8::Integer::New(isolate, magic), v8::Integer::New(isolate, length) };
        for (int index = 0; index < count; ++index)
            values[index + 3] = local(isolate, data[index]);
        v8::Local<v8::Function> result;
        if (!v8::Function::New(scope, &invokeBound, v8::Array::New(isolate, values, count + 3), length, v8::ConstructorBehavior::kThrow).ToLocal(&result))
            return kException;
        if (label)
            result->SetName(name(isolate, label));
        return handle(result);
    });
}

void setConstructorPrototype(Context* context, Value constructor, Value prototype)
{
    defineValue(context, constructor, "prototype", prototype, 0);
    defineValue(context, prototype, "constructor", constructor, kWritable | kConfigurable);
}

bool isUndefined(Value value) { return value.slot == 1 || (value.isHandle() && raw<v8::Value>(value.slot)->IsUndefined()); }
bool isNull(Value value) { return value.slot == 2 || (value.isHandle() && raw<v8::Value>(value.slot)->IsNull()); }
bool isString(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsString(); }
bool isNumber(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsNumber(); }
bool isSymbol(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsSymbol(); }
bool isObject(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsObject(); }
bool isFunction(Context*, Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsFunction(); }
bool isConstructor(Context*, Value value) { return isObject(value) && object(value)->IsConstructor(); }
bool isArray(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsArray(); }
bool isError(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsNativeError(); }
bool isProxy(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsProxy(); }
bool isModule(Value value) { return value.isHandle() && raw<v8::Data>(value.slot)->IsModule(); }
bool isArrayBuffer(Value value) { return value.isHandle() && raw<v8::Value>(value.slot)->IsArrayBuffer(); }

bool isStrictEqual(Context* context, Value left, Value right)
{
    return local(context->runtime, left)->StrictEquals(local(context->runtime, right));
}

bool isSame(Value left, Value right)
{
    if (!left.isHandle() || !right.isHandle())
        return left.slot == right.slot;
    return raw<v8::Value>(left.slot) == raw<v8::Value>(right.slot);
}

int toBool(Context* context, Value value)
{
    if (!value.isHandle())
        return value.slot ? value.slot == 3 : -1;
    return raw<v8::Value>(value.slot)->BooleanValue(context->runtime->isolate);
}

template <typename Function> static int convert(Context* context, Value value, Function&& function)
{
    if (isException(value))
        return -1;
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) { return function(local(isolate, value), scope) ? 0 : -1; });
}

int toInt32(Context* context, i32* output, Value value)
{
    if (value.isHandle() && raw<v8::Value>(value.slot)->IsInt32()) {
        *output = raw<v8::Int32>(value.slot)->Value();
        return 0;
    }
    *output = 0;
    return convert(context, value, [&](auto source, auto scope) { return source->Int32Value(scope).To(output); });
}

int toUint32(Context* context, u32* output, Value value)
{
    if (value.isHandle() && raw<v8::Value>(value.slot)->IsUint32()) {
        *output = raw<v8::Uint32>(value.slot)->Value();
        return 0;
    }
    *output = 0;
    return convert(context, value, [&](auto source, auto scope) { return source->Uint32Value(scope).To(output); });
}

int toFloat64(Context* context, double* output, Value value)
{
    if (value.isHandle() && raw<v8::Value>(value.slot)->IsNumber()) {
        *output = raw<v8::Number>(value.slot)->Value();
        return 0;
    }
    *output = __builtin_nan("");
    return convert(context, value, [&](auto source, auto scope) { return source->NumberValue(scope).To(output); });
}

int toIndex(Context* context, u64* output, Value value)
{
    double number = 0;
    if (isUndefined(value)) {
        *output = 0;
        return 0;
    }
    if (toFloat64(context, &number, value) < 0)
        return -1;
    number = number != number ? 0 : __builtin_trunc(number);
    if (number < 0 || number > 9007199254740991.0) {
        throwRangeError(context, "invalid array index");
        return -1;
    }
    *output = static_cast<u64>(number);
    return 0;
}

int toBigInt64(Context* context, i64* output, Value value)
{
    return convert(context, value, [&](auto source, auto scope) {
        v8::Local<v8::BigInt> number;
        if (!source->ToBigInt(scope).ToLocal(&number))
            return false;
        *output = number->Int64Value();
        return true;
    });
}

int toBigUint64(Context* context, u64* output, Value value)
{
    return convert(context, value, [&](auto source, auto scope) {
        v8::Local<v8::BigInt> number;
        if (!source->ToBigInt(scope).ToLocal(&number))
            return false;
        *output = number->Uint64Value();
        return true;
    });
}

Value toString(Context* context, Value value) { return handle(stringOf(context, value)); }

const char* toCStringLen(Context* context, usize* length, Value value)
{
    v8::Local<v8::String> text;
    if (!stringOf(context, value).ToLocal(&text))
        return nullptr;
    auto* isolate = context->runtime->isolate;
    int plain = 0;
    if (const u8* bytes = access::asciiContent(isolate, text, &plain)) {
        auto* copy = static_cast<char*>(malloc(plain + 1));
        memcpy(copy, bytes, plain);
        copy[plain] = 0;
        if (length)
            *length = plain;
        return copy;
    }
    const int size = text->Utf8Length(isolate);
    auto* output = static_cast<char*>(malloc(size + 1));
    text->WriteUtf8(isolate, output, size);
    output[size] = 0;
    if (length)
        *length = size;
    return output;
}

const char* toCString(Context* context, Value value) { return toCStringLen(context, nullptr, value); }
const char* toCStringLen2(Context* context, usize* length, Value value, bool) { return toCStringLen(context, length, value); }

const u16* toCStringUtf16(Context* context, usize* length, Value value)
{
    v8::Local<v8::String> text;
    if (!stringOf(context, value).ToLocal(&text))
        return nullptr;
    const int size = text->Length();
    auto* output = static_cast<u16*>(malloc((size + 1) * sizeof(u16)));
    text->Write(context->runtime->isolate, 0, size, output);
    output[size] = 0;
    if (length)
        *length = size;
    return output;
}

void freeCString(Context*, const char* text) { free(const_cast<char*>(text)); }
void freeCStringUtf16(Context*, const u16* text) { free(const_cast<u16*>(text)); }

bool appendText(Context* context, Value value, Vector<char>& output)
{
    v8::Local<v8::String> text;
    if (!stringOf(context, value).ToLocal(&text))
        return false;
    auto* isolate = context->runtime->isolate;
    int plain = 0;
    if (const u8* bytes = access::asciiContent(isolate, text, &plain)) {
        output.append(reinterpret_cast<const char*>(bytes), plain);
        return true;
    }
    char buffer[256];
    const int units = text->Length();
    if (units <= static_cast<int>(sizeof(buffer) / 3)) {
        const int written = text->WriteUtf8(isolate, buffer, sizeof(buffer));
        output.append(buffer, written);
        return true;
    }
    const int size = text->Utf8Length(isolate);
    const usize start = output.size();
    output.appendUninitialized(size);
    text->WriteUtf8(isolate, output.data() + start, size);
    return true;
}

Key newKey(Context* context, const char* text) { return newKeyLen(context, text, strlen(text)); }

Key newKeyLen(Context* context, const char* data, usize length)
{
    auto* isolate = context->runtime->isolate;
    v8::Local<v8::String> text = length ? v8::Local<v8::String>() : v8::String::Empty(isolate);
    if (length && !makeString(isolate, data, length, v8::NewStringType::kInternalized).ToLocal(&text))
        return kNoKey;
    return Key { handle(text).slot };
}

Key newKeyUint32(Context* context, u32 index) { return Key { newUint32(context, index).slot }; }

Key valueToKey(Context* context, Value value)
{
    if (value.isHandle()) {
        const auto wanted = raw<v8::Value>(value.slot);
        if (wanted->IsName() || wanted->IsUint32())
            return Key { value.slot };
    }
    const Value text = toString(context, value);
    return Key { text.slot };
}

Value keyToValue(Context* context, Key wanted)
{
    return key(wanted)->IsNumber() ? toString(context, Value { wanted.slot }) : Value { wanted.slot };
}

bool isArrayIndex(Context* context, u32* index, Key wanted)
{
    const auto value = key(wanted);
    if (value->IsUint32()) {
        *index = value.As<v8::Uint32>()->Value();
        return *index != 0xffffffffu;
    }
    if (!value->IsString())
        return false;
    v8::Local<v8::Uint32> number;
    const auto text = value.As<v8::String>();
    if (!text->Length() || text->Length() > 10 || !text->ToArrayIndex(local(context)).ToLocal(&number))
        return false;
    *index = number->Value();
    return true;
}

bool sameKey(Key left, Key right) { return key(left)->StrictEquals(key(right)); }

static v8::Local<v8::Object> receiver(Context* context, Value value)
{
    const auto target = object(value);
    if (target.IsEmpty() && !isException(value))
        throwTypeError(context, "Cannot access a property of a value that is not an object");
    return target;
}

Value property(Context* context, Value target, Key wanted)
{
    const auto from = receiver(context, target);
    if (from.IsEmpty())
        return kException;
    return guarded(context, [&](auto*, auto scope) { return handle(from->Get(scope, key(wanted))); });
}

Value property(Context* context, Value target, const char* label) { return property(context, target, newKey(context, label)); }

int plainNumberCount(Value array)
{
    return array.isHandle() ? access::fastNumberCount(raw<v8::Value>(array.slot)) : -1;
}

bool plainNumbers(Value array, int count, double* output)
{
    return access::fastNumbers(raw<v8::Value>(array.slot), count, output);
}

bool elementNumber(Context* context, Value target, u32 index, double* output)
{
    if (target.isHandle() && access::fastElementNumber(raw<v8::Value>(target.slot), index, output))
        return true;
    return toFloat64(context, output, element(context, target, index)) >= 0;
}

Value element(Context* context, Value target, u32 index)
{
    if (target.isHandle()) {
        const auto found = access::fastElement(context->runtime->isolate, raw<v8::Value>(target.slot), index);
        if (!found.IsEmpty())
            return handle(found);
    }
    const auto from = receiver(context, target);
    if (from.IsEmpty())
        return kException;
    return guarded(context, [&](auto*, auto scope) { return handle(from->Get(scope, index)); });
}

int setProperty(Context* context, Value target, Key wanted, Value value)
{
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(value))
        return -1;
    return guarded(context, [&](auto* isolate, auto scope) { return status(to->Set(scope, key(wanted), local(isolate, value))); });
}

int setProperty(Context* context, Value target, const char* label, Value value)
{
    if (isException(value))
        return -1;
    return setProperty(context, target, newKey(context, label), value);
}

int setElement(Context* context, Value target, u32 index, Value value)
{
    if (target.isHandle() && !isException(value)
        && access::fastSetElement(context->runtime->isolate, raw<v8::Value>(target.slot), index, local(context->runtime, value)))
        return 1;
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(value))
        return -1;
    return guarded(context, [&](auto* isolate, auto scope) { return status(to->Set(scope, index, local(isolate, value))); });
}

int hasProperty(Context* context, Value target, Key wanted)
{
    return guarded(context, [&](auto*, auto scope) { return status(object(target)->Has(scope, key(wanted))); });
}

int defineValue(Context* context, Value target, Key wanted, Value value, int flags)
{
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(value))
        return -1;
    return guarded(context, [&](auto* isolate, v8::Local<v8::Context> scope) {
        v8::Local<v8::Name> label;
        const auto wantedValue = key(wanted);
        if (wantedValue->IsName())
            label = wantedValue.template As<v8::Name>();
        else if (v8::Local<v8::String> text; wantedValue->ToString(scope).ToLocal(&text))
            label = text;
        if ((flags & kOpenProperty) == kOpenProperty)
            return status(to->CreateDataProperty(scope, label, local(isolate, value)));
        return status(to->DefineOwnProperty(scope, label, local(isolate, value), static_cast<v8::PropertyAttribute>(attributesOf(flags))));
    });
}

int defineValue(Context* context, Value target, const char* label, Value value, int flags) { return isException(value) ? -1 : defineValue(context, target, newKey(context, label), value, flags); }

int defineElement(Context* context, Value target, u32 index, Value value, int flags)
{
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(value))
        return -1;
    if ((flags & kOpenProperty) != kOpenProperty)
        return defineValue(context, target, newKeyUint32(context, index), value, flags);
    return guarded(context, [&](auto* isolate, auto scope) { return status(to->CreateDataProperty(scope, index, local(isolate, value))); });
}

int defineAccessor(Context* context, Value target, Key wanted, Value getter, Value setter, int flags)
{
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(getter) || isException(setter))
        return -1;
    return guarded(context, [&](auto* isolate, auto scope) {
        v8::PropertyDescriptor descriptor(local(isolate, getter), local(isolate, setter));
        descriptor.set_configurable(flags & kConfigurable);
        descriptor.set_enumerable(flags & kEnumerable);
        return status(to->DefineProperty(scope, key(wanted).template As<v8::Name>(), descriptor));
    });
}

static void produceLazyValue(v8::Local<v8::Name>, const v8::PropertyCallbackInfo<v8::Value>& info)
{
    v8::Local<v8::Value> value;
    const auto scope = info.GetIsolate()->GetCurrentContext();
    if (info.DataV2().As<v8::Value>().As<v8::Function>()->Call(scope, v8::Undefined(info.GetIsolate()), 0, nullptr).ToLocal(&value))
        info.GetReturnValue().Set(value);
}

int defineLazyValue(Context* context, Value target, Key wanted, Value factory, int flags)
{
    const auto to = receiver(context, target);
    if (to.IsEmpty() || isException(factory))
        return -1;
    return guarded(context, [&](auto* isolate, auto scope) {
        const int attributes = (flags & kConfigurable ? 0 : v8::DontDelete) | (flags & kEnumerable ? 0 : v8::DontEnum) | (flags & kWritable ? 0 : v8::ReadOnly);
        return status(to->SetLazyDataProperty(scope, key(wanted).template As<v8::Name>(), produceLazyValue, local(isolate, factory), static_cast<v8::PropertyAttribute>(attributes)));
    });
}

Value copyObject(Context* context, Value source)
{
    const auto from = receiver(context, source);
    return from.IsEmpty() ? kException : handle(from->Clone().As<v8::Value>());
}

int ownProperty(Context* context, Property* output, Value target, Key wanted)
{
    return guarded(context, [&](auto* isolate, v8::Local<v8::Context> scope) {
        const auto from = object(target);
        const auto exists = from->HasOwnProperty(scope, key(wanted).template As<v8::Name>());
        if (exists.IsNothing())
            return -1;
        if (!exists.FromJust())
            return 0;
        v8::Local<v8::Value> found;
        if (!from->GetOwnPropertyDescriptor(scope, key(wanted).template As<v8::Name>()).ToLocal(&found) || !found->IsObject())
            return -1;
        const auto descriptor = found.As<v8::Object>();
        const auto read = [&](const char* label) { return descriptor->Get(scope, name(isolate, label)).FromMaybe(v8::Undefined(isolate).template As<v8::Value>()); };
        const bool accessor = descriptor->Has(scope, name(isolate, "get")).FromMaybe(false);
        output->flags = (accessor ? kAccessor : 0) | (read("configurable")->IsTrue() ? kConfigurable : 0)
            | (read("enumerable")->IsTrue() ? kEnumerable : 0) | (read("writable")->IsTrue() ? kWritable : 0);
        output->value = accessor ? kUndefined : handle(read("value"));
        output->getter = accessor ? handle(read("get")) : kUndefined;
        output->setter = accessor ? handle(read("set")) : kUndefined;
        return 1;
    });
}

Value prototypeOf(Context*, Value target) { return isObject(target) ? handle(object(target)->GetPrototype()) : kNull; }

int length(Context* context, Value target, i64* output)
{
    if (isArray(target)) {
        *output = raw<v8::Array>(target.slot)->Length();
        return 0;
    }
    const Value value = property(context, target, "length");
    double number = 0;
    if (toFloat64(context, &number, value) < 0)
        return -1;
    *output = number > 0 ? static_cast<i64>(number < 9007199254740991.0 ? number : 9007199254740991.0) : 0;
    return 0;
}

int preventExtensions(Context* context, Value target)
{
    return guarded(context, [&](auto*, auto scope) { return status(access::preventExtensions(scope, object(target))); });
}

int freezeObject(Context* context, Value target)
{
    return guarded(context, [&](auto*, auto scope) { return status(object(target)->SetIntegrityLevel(scope, v8::IntegrityLevel::kFrozen)); });
}

Value call(Context* context, Value function, Value self, int count, const Value* arguments)
{
    Runtime* runtime = context->runtime;
    auto* isolate = runtime->isolate;
    if (!isFunction(context, function))
        return isException(function) ? kException : typeErrorValue(context, "not a function");
    v8::Local<v8::Value> inlined[16];
    std::vector<v8::Local<v8::Value>> large;
    auto* values = inlined;
    if (count > 16) {
        large.resize(count);
        values = large.data();
    }
    for (int index = 0; index < count; ++index)
        values[index] = local(isolate, arguments[index]);
    Entered entered(context);
    v8::EscapableHandleScope scope(isolate);
    v8::TryCatch attempt(isolate);
    v8::Local<v8::Value> result;
    if (raw<v8::Function>(function.slot)->Call(local(context), local(isolate, self), count, values).ToLocal(&result))
        return handle(scope.Escape(result));
    return keep(runtime, attempt);
}

Value construct(Context* context, Value function, int count, const Value* arguments)
{
    if (!isConstructor(context, function))
        return typeErrorValue(context, "not a constructor");
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) {
        std::vector<v8::Local<v8::Value>> values(count);
        for (int index = 0; index < count; ++index)
            values[index] = local(isolate, arguments[index]);
        return handle(object(function)->CallAsConstructor(scope, count, values.data()));
    });
}

Value throwValue(Context* context, Value value) { return raise(context->runtime, local(context->runtime, value)); }

#define MH_DEFINE_THROW(function, factory)                          \
    Value function(Context* context, const char* format, ...)       \
    {                                                               \
        va_list arguments;                                          \
        va_start(arguments, format);                                \
        const Value result = raise(context, &factory, format, arguments); \
        va_end(arguments);                                          \
        return result;                                              \
    }

MH_DEFINE_THROW(throwTypeError, v8::Exception::TypeError)
MH_DEFINE_THROW(throwRangeError, v8::Exception::RangeError)
MH_DEFINE_THROW(throwReferenceError, v8::Exception::ReferenceError)
MH_DEFINE_THROW(throwSyntaxError, v8::Exception::SyntaxError)
MH_DEFINE_THROW(throwInternalError, v8::Exception::Error)
MH_DEFINE_THROW(throwPlainError, v8::Exception::Error)

#undef MH_DEFINE_THROW

Value throwDOMException(Context* context, const char* label, const char* format, ...)
{
    char buffer[512];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(buffer, sizeof(buffer), format, arguments);
    va_end(arguments);
    if (context->domException.IsEmpty())
        return throwPlainError(context, "%s: %s", label, buffer);
    const Value values[] { newString(context, buffer), newString(context, label) };
    const Value error = construct(context, handle(context->domException.Get(context->runtime->isolate)), 2, values);
    return isException(error) ? kException : throwValue(context, error);
}

Value throwOutOfMemory(Context* context) { return throwInternalError(context, "out of memory"); }

Value takeException(Context* context)
{
    return handle(takeError(context->runtime));
}

void locateError(Context* context, Value error, ErrorSite& site)
{
    guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> Value {
        const auto message = v8::Exception::CreateMessage(isolate, raw<v8::Value>(error.slot));
        const auto append = [&](v8::Local<v8::Value> value, Vector<char>& output) {
            v8::String::Utf8Value text(isolate, value);
            if (*text)
                output.append(*text, static_cast<usize>(text.length()));
        };
        const auto constructor = context->domException.Get(isolate);
        const auto value = raw<v8::Value>(error.slot);
        v8::Local<v8::Value> name;
        v8::Local<v8::Value> detail;
        if (!constructor.IsEmpty() && value->IsObject() && value->InstanceOf(scope, constructor).FromMaybe(false)
            && value.As<v8::Object>()->Get(scope, v8::String::NewFromUtf8Literal(isolate, "name")).ToLocal(&name)
            && value.As<v8::Object>()->Get(scope, v8::String::NewFromUtf8Literal(isolate, "message")).ToLocal(&detail)) {
            site.message.append("Uncaught ", 9);
            append(name, site.message);
            site.message.append(": ", 2);
            append(detail, site.message);
        } else {
            append(message->Get(), site.message);
        }
        const auto file = message->GetScriptResourceName();
        if (!file.IsEmpty() && file->IsString())
            append(file, site.file);
        site.line = static_cast<u32>(message->GetLineNumber(scope).FromMaybe(0));
        site.column = site.line ? static_cast<u32>(message->GetStartColumn(scope).FromMaybe(0)) + 1 : 0;
        return kUndefined;
    });
}

bool hasException(Context* context) { return context->runtime->hasException; }

u8* arrayBufferBytes(Context* context, usize* length, Value value)
{
    static u8 empty;
    *length = 0;
    if (!isArrayBuffer(value)) {
        throwTypeError(context, "ArrayBuffer expected");
        return nullptr;
    }
    const auto buffer = raw<v8::ArrayBuffer>(value.slot);
    if (buffer->WasDetached()) {
        throwTypeError(context, "ArrayBuffer is detached");
        return nullptr;
    }
    *length = buffer->ByteLength();
    return *length ? static_cast<u8*>(buffer->Data()) : &empty;
}

u8* bufferSource(Context* context, usize* length, Value value, bool)
{
    static u8 empty;
    *length = 0;
    if (value.isHandle()) {
        const auto source = raw<v8::Value>(value.slot);
        if (source->IsArrayBuffer())
            return arrayBufferBytes(context, length, value);
        if (source->IsSharedArrayBuffer()) {
            const auto shared = source.As<v8::SharedArrayBuffer>();
            *length = shared->ByteLength();
            return *length ? static_cast<u8*>(shared->Data()) : &empty;
        }
        if (source->IsArrayBufferView()) {
            const auto view = source.As<v8::ArrayBufferView>();
            const auto buffer = view->Buffer();
            if (!buffer->WasDetached()) {
                *length = view->ByteLength();
                return *length ? static_cast<u8*>(buffer->Data()) + view->ByteOffset() : &empty;
            }
        }
    }
    throwTypeError(context, "ArrayBuffer or ArrayBufferView expected");
    return nullptr;
}

Value typedArrayBuffer(Context* context, Value value, usize* offset, usize* length, usize* elementSize)
{
    if (!value.isHandle() || !raw<v8::Value>(value.slot)->IsTypedArray())
        return typeErrorValue(context, "not a TypedArray");
    const auto array = raw<v8::TypedArray>(value.slot);
    if (offset)
        *offset = array->ByteOffset();
    if (length)
        *length = array->ByteLength();
    if (elementSize) {
        static constexpr u8 sizes[] { 1, 1, 1, 1, 2, 2, 4, 4, 8, 8, 2, 4, 8 };
        *elementSize = sizes[static_cast<int>(typedArrayKind(value)) + 1];
    }
    return handle(array->Buffer());
}

TypedArrayKind typedArrayKind(Value value)
{
    if (!value.isHandle())
        return TypedArrayKind::None;
    const auto array = raw<v8::Value>(value.slot);
    if (!array->IsTypedArray())
        return TypedArrayKind::None;
    if (array->IsUint8Array())
        return TypedArrayKind::Uint8;
    if (array->IsUint8ClampedArray())
        return TypedArrayKind::Uint8Clamped;
    if (array->IsInt8Array())
        return TypedArrayKind::Int8;
    if (array->IsInt16Array())
        return TypedArrayKind::Int16;
    if (array->IsUint16Array())
        return TypedArrayKind::Uint16;
    if (array->IsInt32Array())
        return TypedArrayKind::Int32;
    if (array->IsUint32Array())
        return TypedArrayKind::Uint32;
    if (array->IsBigInt64Array())
        return TypedArrayKind::BigInt64;
    if (array->IsBigUint64Array())
        return TypedArrayKind::BigUint64;
    return array->IsFloat32Array() ? TypedArrayKind::Float32 : TypedArrayKind::Float64;
}

void detachArrayBuffer(Context* context, Value value)
{
    if (isArrayBuffer(value))
        guarded(context, [&](auto*, auto) { return raw<v8::ArrayBuffer>(value.slot)->Detach(v8::Local<v8::Value>()).FromMaybe(false); });
}

void detachArrayBuffer(Runtime*, Value value)
{
    const auto buffer = raw<v8::ArrayBuffer>(value.slot);
    access::setDetachable(buffer, true);
    buffer->Detach(v8::Local<v8::Value>()).Check();
}

bool canTransferArrayBuffer(Value value)
{
    if (!isArrayBuffer(value))
        return false;
    const auto buffer = raw<v8::ArrayBuffer>(value.slot);
    return buffer->IsDetachable() && !buffer->WasDetached();
}

void preventArrayBufferTransfer(Context*, Value value)
{
    if (isArrayBuffer(value))
        access::setDetachable(raw<v8::ArrayBuffer>(value.slot), false);
}

Value compile(Context* context, const char* text, usize length, const char* label, CompileKind kind, bool native, CodeCache* cache)
{
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context>) -> Value {
        v8::Local<v8::String> code;
        if (native && isAscii(text, length)) {
            if (!v8::String::NewExternalOneByte(isolate, new StaticText(text, length)).ToLocal(&code))
                return kException;
        } else if (!length) {
            code = v8::String::Empty(isolate);
        } else if (!makeString(isolate, text, length).ToLocal(&code)) {
            return kException;
        }
        v8::ScriptOrigin origin(name(isolate, label), 0, 0, false, -1, v8::Local<v8::Value>(), false, false, kind == CompileKind::Module);
        auto* cached = cache && cache->bytes ? new v8::ScriptCompiler::CachedData(cache->bytes, static_cast<int>(cache->size)) : nullptr;
        v8::ScriptCompiler::Source source(code, origin, cached);
        const auto option = cached ? v8::ScriptCompiler::kConsumeCodeCache : v8::ScriptCompiler::kNoCompileOptions;
        Value result;
        if (kind == CompileKind::Module) {
            v8::Local<v8::Module> module;
            if (!v8::ScriptCompiler::CompileModule(isolate, &source, option).ToLocal(&module))
                return kException;
            ModuleRecord record;
            record.module.Reset(isolate, module);
            record.name = strdup(label);
            context->modules.emplace(module->GetIdentityHash(), std::move(record));
            result = handle(module);
        } else {
            v8::Local<v8::UnboundScript> script;
            if (!v8::ScriptCompiler::CompileUnboundScript(isolate, &source, option).ToLocal(&script))
                return kException;
            if (native)
                access::markNative(script);
            result = handle(script);
        }
        if (cached)
            cache->rejected = cached->rejected;
        return result;
    });
}

u8* createCodeCache(Context*, usize* size, Value code)
{
    std::unique_ptr<v8::ScriptCompiler::CachedData> data(isModule(code)
            ? v8::ScriptCompiler::CreateCodeCache(raw<v8::Module>(code.slot)->GetUnboundModuleScript())
            : v8::ScriptCompiler::CreateCodeCache(raw<v8::UnboundScript>(code.slot)));
    if (!data)
        return nullptr;
    *size = data->length;
    auto* bytes = static_cast<u8*>(malloc(data->length));
    memcpy(bytes, data->data, data->length);
    return bytes;
}

Value evaluateCompiled(Context* context, Value code)
{
    if (isException(code))
        return kException;
    return guarded(context, [&](v8::Isolate*, v8::Local<v8::Context> scope) -> Value {
        if (isModule(code)) {
            const auto module = raw<v8::Module>(code.slot);
            if (module->GetStatus() < v8::Module::kInstantiated && !module->InstantiateModule(scope, &resolveModule).FromMaybe(false))
                return kException;
            return handle(module->Evaluate(scope));
        }
        return handle(raw<v8::UnboundScript>(code.slot)->BindToCurrentContext()->Run(scope));
    });
}

Value evaluate(Context* context, const char* source, usize length, const char* label, bool native)
{
    if (!native)
        return evaluateCompiled(context, compile(context, source, length, label, CompileKind::Classic));
    Runtime* runtime = context->runtime;
    auto& known = runtime->builtins[source];
    if (known.IsEmpty()) {
        const Value script = compile(context, source, length, label, CompileKind::Classic, true);
        if (isException(script))
            return kException;
        known.Reset(runtime->isolate, raw<v8::UnboundScript>(script.slot));
    }
    return evaluateCompiled(context, handle(known.Get(runtime->isolate)));
}

static v8::MaybeLocal<v8::Promise> evaluateValueModule(v8::Local<v8::Context> scope, v8::Local<v8::Module> module)
{
    auto* isolate = v8::Isolate::GetCurrent();
    for (const ValueModule& entry : contextFor(scope)->valueModules) {
        if (entry.module != module)
            continue;
        v8::Local<v8::Promise::Resolver> resolver;
        if (module->SetSyntheticModuleExport(isolate, name(isolate, "default"), entry.value.Get(isolate)).IsNothing()
            || !v8::Promise::Resolver::New(scope).ToLocal(&resolver) || resolver->Resolve(scope, v8::Undefined(isolate)).IsNothing())
            return {};
        return resolver->GetPromise();
    }
    return {};
}

Value valueModule(Context* context, const char* label, Value value)
{
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context>) -> Value {
        const v8::Local<v8::String> exported = name(isolate, "default");
        const auto module = v8::Module::CreateSyntheticModule(isolate, name(isolate, label), std::span<const v8::Local<v8::String>>(&exported, 1), &evaluateValueModule);
        ValueModule entry;
        entry.module.Reset(isolate, module);
        entry.value.Reset(isolate, local(context->runtime, value));
        context->valueModules.push_back(std::move(entry));
        return handle(module);
    });
}

int linkModule(Context* context, Value module)
{
    return guarded(context, [&](v8::Isolate*, v8::Local<v8::Context> scope) { return status(raw<v8::Module>(module.slot)->InstantiateModule(scope, &resolveModule)); });
}

Value moduleNamespace(Context* context, Value module)
{
    const auto target = raw<v8::Module>(module.slot);
    if (target->GetStatus() < v8::Module::kInstantiated && linkModule(context, module) < 0)
        return kException;
    return handle(target->GetModuleNamespace());
}

Value moduleRequests(Context* context, Value module)
{
    const auto requests = raw<v8::Module>(module.slot)->GetModuleRequests();
    const Value result = newArray(context);
    for (int index = 0; index < requests->Length(); ++index) {
        const auto request = requests->Get(index).As<v8::ModuleRequest>();
        const Value item = newObject(context);
        setProperty(context, item, "specifier", handle(request->GetSpecifier()));
        const auto assertions = request->GetImportAttributes();
        Value attributes = kUndefined;
        if (assertions->Length()) {
            attributes = newObject(context);
            for (int entry = 0; entry + 2 < assertions->Length(); entry += 3)
                setProperty(context, attributes, Key { handle(assertions->Get(entry).As<v8::Value>()).slot }, handle(assertions->Get(entry + 1).As<v8::Value>()));
        }
        setProperty(context, item, "attributes", attributes);
        setElement(context, result, index, item);
    }
    return result;
}

u8* compileDetached(const char*, usize, const char*, CompileKind, usize*) { return nullptr; }

Value parseJson(Context* context, const char* text, usize length, const char*)
{
    const Value source = newStringLen(context, text, length);
    if (isException(source))
        return kException;
    return guarded(context, [&](v8::Isolate*, v8::Local<v8::Context> scope) { return handle(v8::JSON::Parse(scope, raw<v8::String>(source.slot))); });
}

u8* serialize(Context* context, usize* size, Value value)
{
    if (isException(value))
        return nullptr;
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> u8* {
        CloneWriter writer(context);
        v8::ValueSerializer serializer(isolate, &writer);
        serializer.WriteHeader();
        if (!serializer.WriteValue(scope, local(isolate, value)).FromMaybe(false))
            return nullptr;
        const auto result = serializer.Release();
        *size = result.second;
        return result.first;
    });
}

bool canDeserialize(Context*, const u8* bytes, usize size)
{
    constexpr u8 kVersionTag = 0xff;
    return size >= 2 && bytes[0] == kVersionTag;
}

Value deserialize(Context* context, const u8* bytes, usize size)
{
    if (!canDeserialize(context, bytes, size))
        return throwDOMException(context, "DataCloneError", "The stored value has an unknown format");
    return guarded(context, [&](v8::Isolate* isolate, v8::Local<v8::Context> scope) -> Value {
        std::unique_ptr<u8, void (*)(void*)> aligned(static_cast<u8*>(malloc(size)), &free);
        memcpy(aligned.get(), bytes, size);
        v8::ValueDeserializer reader(isolate, aligned.get(), size);
        if (!reader.ReadHeader(scope).FromMaybe(false))
            return kException;
        return handle(reader.ReadValue(scope));
    });
}

void enqueueMicrotask(Context* context, Value function)
{
    context->runtime->isolate->EnqueueMicrotask(raw<v8::Function>(function.slot));
}

void* allocate(usize size) { return malloc(size); }
void* reallocate(void* pointer, usize size) { return realloc(pointer, size); }
void release(void* pointer) { free(pointer); }

}
