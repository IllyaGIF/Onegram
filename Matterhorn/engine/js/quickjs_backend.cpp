#include "js/js.h"

#include "base/hash_map.h"
#include "base/memory.h"
#include "platform/clock.h"
#include "platform/thread.h"
#include "platform/trace.h"
#include "quickjs/quickjs.h"
#include "script/script_memory.h"
#include "script/script_runtime.h"

#include <pthread.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

namespace mh::js {

const bool kCompilesDetached = true;

namespace {

constexpr usize kChunkValues = 254;
constexpr int kInlineArguments = 8;
constexpr usize kCollectionThreshold = 4u << 20;
constexpr usize kCollectionGrowth = 6u << 20;
constexpr u64 kCollectionInterval = 500;
constexpr u64 kJitReportInterval = 5000;
constexpr u32 kIndexedLookupSlot = 0;

struct CompiledBuiltin {
    const char* name;
    usize size;
    const char* bytes;
};

constexpr CompiledBuiltin kCompiledBuiltins[] = {
#include "builtins.inc"
};

struct HandleChunk {
    HandleChunk* previous;
    HandleChunk* next;
    JSValue values[kChunkValues];
};

struct NativeEntry {
    void* function;
    int magic;
    int length;
};

struct ClassRecord {
    Runtime* runtime;
    ClassDefinition definition;
    JSClassExoticMethods exotic;
};

struct Cell {
    JSValue value;
    Runtime* runtime;
};

struct Holder {
    ClassRecord* record;
    void* opaque;
    Anchor* anchor;
    Cell* weak;
    JSValue slots[1];
};

template <typename T, typename... Arguments> T* create(Arguments&&... arguments)
{
    return constructAt<T>(memory::allocate(Pool::Script, sizeof(T)), forward<Arguments>(arguments)...);
}

template <typename T> void destroy(T* object)
{
    destroyAt(object);
    memory::deallocate(Pool::Script, object, sizeof(T));
}

}

struct Runtime {
    JSRuntime* raw { nullptr };
    void* opaque { nullptr };
    HandleChunk* chunk { nullptr };
    usize used { 0 };
    script::ScriptMemory memory;
    Vector<NativeEntry, Pool::Script> natives;
    HashMap<u64, u32, DefaultHash<u64>, Pool::Script> nativeIndices;
    Vector<ClassRecord*, Pool::Script> classes;
    ClassId firstClass { 0 };
    ClassId windowClass { 0 };
    ClassId contextClass { 0 };
    CollectionHook collectionHook { nullptr };
    void* collectionOpaque { nullptr };
    int (*interrupt)(Runtime*, void*) { nullptr };
    void* interruptOpaque { nullptr };
    void (*rejection)(Context*, Value, Value, bool) { nullptr };
    ModuleLoader loader;
    usize collectedSize { 0 };
    usize nodeMemory { 0 };
    u64 collectedTime { 0 };
    u64 nextJitReport { 0 };
    u32 collections { 0 };
};

struct Context {
    Runtime* runtime { nullptr };
    JSContext* raw { nullptr };
    void* opaque { nullptr };
};

namespace {

ClassId firstCustomClass;
pthread_key_t currentKey;
pthread_once_t currentOnce = PTHREAD_ONCE_INIT;

void createCurrentKey() { pthread_key_create(&currentKey, nullptr); }
Runtime* current() { return static_cast<Runtime*>(pthread_getspecific(currentKey)); }
void setCurrent(Runtime* runtime) { pthread_setspecific(currentKey, runtime); }

Runtime* runtimeFor(JSRuntime* raw) { return static_cast<Runtime*>(JS_GetRuntimeOpaque(raw)); }
Context* contextFor(JSContext* raw) { return raw ? static_cast<Context*>(JS_GetContextOpaque(raw)) : nullptr; }

JSValue raw(Value value)
{
    switch (value.slot) {
    case 0:
        return JS_EXCEPTION;
    case 1:
        return JS_UNDEFINED;
    case 2:
        return JS_NULL;
    case 3:
        return JS_TRUE;
    case 4:
        return JS_FALSE;
    default:
        return *reinterpret_cast<const JSValue*>(value.slot);
    }
}

JSValue argument(Value value) { return isException(value) ? JS_UNDEFINED : raw(value); }
JSValue owned(Context* context, Value value) { return JS_DupValue(context->raw, raw(value)); }

Value constant(JSValueConst value)
{
    switch (JS_VALUE_GET_TAG(value)) {
    case JS_TAG_EXCEPTION:
        return kException;
    case JS_TAG_NULL:
        return kNull;
    case JS_TAG_BOOL:
        return JS_VALUE_GET_BOOL(value) ? kTrue : kFalse;
    default:
        return kUndefined;
    }
}

bool isConstant(JSValueConst value)
{
    switch (JS_VALUE_GET_TAG(value)) {
    case JS_TAG_EXCEPTION:
    case JS_TAG_NULL:
    case JS_TAG_BOOL:
    case JS_TAG_UNDEFINED:
    case JS_TAG_UNINITIALIZED:
        return true;
    default:
        return false;
    }
}

Value borrow(const JSValueConst* value)
{
    return isConstant(*value) ? constant(*value) : Value { reinterpret_cast<uptr>(value) };
}

HandleChunk* newChunk(HandleChunk* previous)
{
    auto* chunk = static_cast<HandleChunk*>(memory::allocate(Pool::Script, sizeof(HandleChunk)));
    chunk->previous = previous;
    chunk->next = nullptr;
    return chunk;
}

JSValue* keep(Runtime* runtime, JSValue value)
{
    if (MH_UNLIKELY(runtime->used == kChunkValues)) {
        if (!runtime->chunk->next)
            runtime->chunk->next = newChunk(runtime->chunk);
        runtime->chunk = runtime->chunk->next;
        runtime->used = 0;
    }
    JSValue* slot = &runtime->chunk->values[runtime->used++];
    *slot = value;
    return slot;
}

Value handle(Runtime* runtime, JSValue value)
{
    return isConstant(value) ? constant(value) : Value { reinterpret_cast<uptr>(keep(runtime, value)) };
}

Value handle(Context* context, JSValue value) { return handle(context->runtime, value); }

Key keyHandle(Context* context, JSAtom atom)
{
    if (atom == JS_ATOM_NULL)
        return kNoKey;
    keep(context->runtime, JS_MKVAL(JS_TAG_CATCH_OFFSET, static_cast<int32_t>(atom)));
    return Key { atom };
}

JSAtom atomOf(Key key) { return static_cast<JSAtom>(key.slot); }

void releaseHandles(Runtime* runtime, HandleChunk* chunk, usize used)
{
    while (runtime->chunk != chunk || runtime->used != used) {
        if (!runtime->used) {
            runtime->chunk = runtime->chunk->previous;
            runtime->used = kChunkValues;
            continue;
        }
        const JSValue value = runtime->chunk->values[--runtime->used];
        if (JS_VALUE_GET_TAG(value) == JS_TAG_CATCH_OFFSET)
            JS_FreeAtomRT(runtime->raw, static_cast<JSAtom>(JS_VALUE_GET_INT(value)));
        else
            JS_FreeValueRT(runtime->raw, value);
    }
}

class Handles {
public:
    explicit Handles(Runtime* runtime)
        : m_runtime(runtime)
        , m_chunk(runtime->chunk)
        , m_used(runtime->used)
    {
    }
    ~Handles() { releaseHandles(m_runtime, m_chunk, m_used); }
    Handles(const Handles&) = delete;
    Handles& operator=(const Handles&) = delete;

private:
    Runtime* m_runtime;
    HandleChunk* m_chunk;
    usize m_used;
};

Holder* holderOf(JSValueConst value)
{
    JSClassID id = 0;
    void* found = JS_GetAnyOpaque(value, &id);
    return id >= firstCustomClass ? static_cast<Holder*>(found) : nullptr;
}

Holder* holderOf(Value value) { return value.isHandle() ? holderOf(raw(value)) : nullptr; }

usize holderSize(const ClassRecord* record)
{
    const usize slots = record->definition.slots > 1 ? record->definition.slots : 1;
    return offsetof(Holder, slots) + slots * sizeof(JSValue);
}

Value attachHolder(Context* context, JSValue object, ClassRecord* record)
{
    if (JS_IsException(object))
        return kException;
    auto* holder = static_cast<Holder*>(js_malloc(context->raw, holderSize(record)));
    if (!holder) {
        JS_FreeValue(context->raw, object);
        return kException;
    }
    holder->record = record;
    holder->opaque = nullptr;
    holder->anchor = nullptr;
    holder->weak = nullptr;
    for (u32 index = 0; index < record->definition.slots || !index; ++index)
        holder->slots[index] = JS_UNDEFINED;
    JS_SetOpaque(object, holder);
    return handle(context, object);
}

void finalizeObject(JSRuntime* raw, JSValueConst value)
{
    Holder* holder = holderOf(value);
    if (!holder)
        return;
    JS_SetOpaque(value, nullptr);
    Runtime* runtime = holder->record->runtime;
    if (Cell* weak = holder->weak)
        weak->value = JS_UNDEFINED;
    if (Anchor* anchor = holder->anchor) {
        void* owner = anchor->m_owner;
        auto* collected = anchor->m_collected;
        destroy(reinterpret_cast<Cell*>(anchor->m_slot));
        anchor->m_slot = 0;
        anchor->m_owner = nullptr;
        collected(runtime, owner);
    }
    if (holder->opaque && holder->record->definition.finalize)
        holder->record->definition.finalize(runtime, holder->opaque);
    for (u32 index = 0; index < holder->record->definition.slots; ++index)
        JS_FreeValueRT(raw, holder->slots[index]);
    js_free_rt(raw, holder);
}

void markObject(JSRuntime* raw, JSValueConst value, JS_MarkFunc* mark)
{
    if (const Holder* holder = holderOf(value)) {
        for (u32 index = 0; index < holder->record->definition.slots; ++index)
            JS_MarkValue(raw, holder->slots[index], mark);
    }
}

int findExotic(JSContext* raw, JSPropertyDescriptor* descriptor, JSValueConst object, JSAtom key)
{
    const Holder* holder = holderOf(object);
    if (!holder)
        return 0;
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    Property property;
    const int found = holder->record->definition.exotic->find(context, borrow(&object), Key { key }, &property);
    if (found <= 0 || !descriptor)
        return found;
    descriptor->flags = (property.flags & kOpenProperty) | (property.flags & kAccessor ? JS_PROP_GETSET : 0);
    descriptor->value = owned(context, property.value);
    descriptor->getter = owned(context, property.getter);
    descriptor->setter = owned(context, property.setter);
    return found;
}

int listExotic(JSContext* raw, JSPropertyEnum** keys, u32* count, JSValueConst object)
{
    *keys = nullptr;
    *count = 0;
    const Holder* holder = holderOf(object);
    if (!holder || !holder->record->definition.exotic->names)
        return 0;
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    Vector<PropertyName> names;
    if (holder->record->definition.exotic->names(context, borrow(&object), names) < 0)
        return -1;
    if (names.isEmpty())
        return 0;
    *keys = static_cast<JSPropertyEnum*>(js_malloc(raw, sizeof(JSPropertyEnum) * names.size()));
    if (!*keys)
        return -1;
    for (usize index = 0; index < names.size(); ++index)
        (*keys)[index] = { names[index].enumerable, JS_DupAtom(raw, atomOf(names[index].key)) };
    *count = static_cast<u32>(names.size());
    return 0;
}

int refuse(JSContext* raw, const char* refusal, int flags)
{
    if (!(flags & JS_PROP_THROW))
        return 0;
    JS_ThrowTypeError(raw, "%s", refusal);
    return -1;
}

int defineExotic(JSContext* raw, JSValueConst object, JSAtom key, JSValueConst value, JSValueConst getter, JSValueConst setter, int flags)
{
    if (const Holder* holder = holderOf(object)) {
        const Exotic& exotic = *holder->record->definition.exotic;
        Context* context = contextFor(raw);
        Handles handles(context->runtime);
        if (exotic.assign && (flags & JS_PROP_HAS_VALUE)) {
            const int assigned = exotic.assign(context, borrow(&object), Key { key }, borrow(&value));
            if (assigned)
                return assigned;
        }
        const int reserved = exotic.reserves ? exotic.reserves(context, borrow(&object), Key { key }) : 0;
        if (reserved < 0)
            return -1;
        if (reserved)
            return refuse(raw, exotic.refusal, flags);
    }
    return JS_DefineProperty(raw, object, key, value, getter, setter, flags | JS_PROP_NO_EXOTIC);
}

int deleteExotic(JSContext* raw, JSValueConst object, JSAtom key)
{
    const Holder* holder = holderOf(object);
    if (holder && holder->record->definition.exotic->permanent)
        return 0;
    const int found = findExotic(raw, nullptr, object, key);
    return found < 0 ? found : !found;
}

int findWindowIndex(Context* context, Value object, Key key, Property* property)
{
    u32 index = 0;
    if (!isArrayIndex(context, &index, key))
        return 0;
    const Value argument = newUint32(context, index);
    const Value value = call(context, slot(object, kIndexedLookupSlot), kUndefined, 1, &argument);
    if (isException(value))
        return -1;
    *property = { kConfigurable | kEnumerable, value, kUndefined, kUndefined };
    return !isUndefined(value);
}

int listWindowIndices(Context* context, Value object, Vector<PropertyName>& names)
{
    u32 count = 0;
    const Value undefined = kUndefined;
    const Value length = call(context, slot(object, kIndexedLookupSlot), kUndefined, 1, &undefined);
    if (isException(length) || toUint32(context, &count, length) < 0)
        return -1;
    for (u32 index = 0; index < count; ++index)
        names.push({ true, newKeyUint32(context, index) });
    return 0;
}

int reservesWindowIndex(Context* context, Value, Key key)
{
    u32 index = 0;
    return isArrayIndex(context, &index, key);
}

constexpr Exotic kWindowIndices {
    .find = &findWindowIndex,
    .names = &listWindowIndices,
    .reserves = &reservesWindowIndex,
    .refusal = "Cannot define an indexed Window property",
    .indexed = true,
};

ClassId registerClass(Runtime* runtime, const ClassDefinition& definition, bool extensible)
{
    auto* record = create<ClassRecord>(ClassRecord { runtime, definition, {} });
    JSClassDef native {};
    native.class_name = definition.name;
    native.finalizer = &finalizeObject;
    native.gc_mark = &markObject;
    if (definition.exotic) {
        record->exotic.get_own_property = &findExotic;
        record->exotic.get_own_property_names = &listExotic;
        record->exotic.define_own_property = &defineExotic;
        record->exotic.delete_property = &deleteExotic;
        record->exotic.immutable_prototype = definition.exotic->immutablePrototype;
        record->exotic.reject_own_writes = definition.exotic->permanent;
        record->exotic.always_extensible = !extensible;
        native.exotic = &record->exotic;
    }
    JSClassID id = 0;
    JS_NewClassID(runtime->raw, &id);
    if (!runtime->firstClass)
        runtime->firstClass = id;
    runtime->classes.push(record);
    JS_NewClass(runtime->raw, id, &native);
    return id;
}

ClassRecord* recordFor(Runtime* runtime, ClassId id) { return runtime->classes[id - runtime->firstClass]; }

class Arguments {
public:
    Arguments(int count, const JSValueConst* values, int minimum)
    {
        const int size = count > minimum ? count : minimum;
        if (size > kInlineArguments) {
            m_large.resize(static_cast<usize>(size));
            m_values = m_large.data();
        }
        for (int index = 0; index < count; ++index)
            m_values[index] = borrow(&values[index]);
    }
    Value* values() { return m_values; }

private:
    Value m_inlined[kInlineArguments];
    Vector<Value, Pool::Script> m_large;
    Value* m_values { m_inlined };
};

class RawArguments {
public:
    RawArguments(int count, const Value* values)
    {
        if (count > kInlineArguments) {
            m_large.resize(static_cast<usize>(count));
            m_values = m_large.data();
        }
        for (int index = 0; index < count; ++index)
            m_values[index] = argument(values[index]);
    }
    JSValue* values() { return m_values; }

private:
    JSValue m_inlined[kInlineArguments];
    Vector<JSValue, Pool::Script> m_large;
    JSValue* m_values { m_inlined };
};

const NativeEntry& nativeEntry(const Context* context, int index) { return context->runtime->natives[static_cast<u16>(index)]; }

JSValue invokeFunction(JSContext* raw, JSValueConst self, int count, JSValueConst* values, int index)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    const NativeEntry entry = nativeEntry(context, index);
    Arguments arguments(count, values, entry.length);
    return owned(context, reinterpret_cast<NativeFunction>(entry.function)(context, borrow(&self), count, arguments.values()));
}

JSValue invokeMagic(JSContext* raw, JSValueConst self, int count, JSValueConst* values, int index)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    const NativeEntry entry = nativeEntry(context, index);
    Arguments arguments(count, values, entry.length);
    return owned(context, reinterpret_cast<NativeMagicFunction>(entry.function)(context, borrow(&self), count, arguments.values(), entry.magic));
}

JSValue invokeGetter(JSContext* raw, JSValueConst self, int index)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    return owned(context, reinterpret_cast<NativeGetter>(nativeEntry(context, index).function)(context, borrow(&self)));
}

JSValue invokeMagicGetter(JSContext* raw, JSValueConst self, int index)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    const NativeEntry entry = nativeEntry(context, index);
    return owned(context, reinterpret_cast<NativeMagicGetter>(entry.function)(context, borrow(&self), entry.magic));
}

JSValue invokeMagicSetter(JSContext* raw, JSValueConst self, JSValueConst value, int index)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    const NativeEntry entry = nativeEntry(context, index);
    return owned(context, reinterpret_cast<NativeMagicSetter>(entry.function)(context, borrow(&self), borrow(&value), entry.magic));
}

JSValue invokeData(JSContext* raw, JSValueConst self, int count, JSValueConst* values, int index, JSValueConst* data)
{
    Context* context = contextFor(raw);
    Handles handles(context->runtime);
    const NativeEntry entry = nativeEntry(context, index);
    Arguments arguments(count, values, JS_VALUE_GET_INT(data[1]));
    Value bound[kInlineArguments];
    const int size = JS_VALUE_GET_INT(data[2]);
    for (int position = 0; position < size; ++position)
        bound[position] = borrow(&data[position + 3]);
    return owned(context, reinterpret_cast<NativeDataFunction>(entry.function)(context, borrow(&self), count, arguments.values(), JS_VALUE_GET_INT(data[0]), bound));
}

int nativeIndex(Runtime* runtime, void* function, int magic, int length)
{
    const u64 identity = static_cast<u64>(reinterpret_cast<uptr>(function)) << 16 | static_cast<u16>(magic);
    if (const u32* known = runtime->nativeIndices.find(identity)) {
        NativeEntry& entry = runtime->natives[*known];
        if (entry.length < length)
            entry.length = length;
        return static_cast<int>(*known);
    }
    const u32 index = static_cast<u32>(runtime->natives.size());
    runtime->natives.push({ function, magic, length });
    runtime->nativeIndices.set(identity, index);
    return static_cast<int>(index);
}

Value makeFunction(Context* context, JSCFunctionType trampoline, JSCFunctionEnum kind, void* function, const char* label, int length, int magic)
{
    const int index = nativeIndex(context->runtime, function, magic, length);
    if (index > 0xffff || magic < 0 || magic > 0xffff)
        return throwInternalError(context, "Too many native functions");
    return handle(context, JS_NewCFunction2(context->raw, trampoline.generic, label ? label : "", length, kind, index));
}

void collectionBegins(JSRuntime* raw, void*)
{
    Runtime* runtime = runtimeFor(raw);
    if (!runtime->collectionHook)
        return;
    Handles handles(runtime);
    runtime->collectionHook(runtime, CollectionStage::FullBegins, runtime->collectionOpaque);
}

int interrupted(JSRuntime* raw, void*)
{
    Runtime* runtime = runtimeFor(raw);
    if (!runtime->interrupt)
        return 0;
    Handles handles(runtime);
    return runtime->interrupt(runtime, runtime->interruptOpaque);
}

void rejected(JSContext* raw, JSValueConst promise, JSValueConst reason, bool handled, void*)
{
    Context* context = contextFor(raw);
    if (!context || !context->opaque || !context->runtime->rejection)
        return;
    Handles handles(context->runtime);
    context->runtime->rejection(context, borrow(&promise), borrow(&reason), handled);
}

bool prepareMeta(Context* context, JSModuleDef* module)
{
    const auto prepare = context->runtime->loader.meta;
    JSContext* raw = context->raw;
    if (!prepare || !isUndefined(handle(context, JS_GetModulePrivateValue(raw, module))))
        return true;
    const Value meta = handle(context, JS_GetImportMeta(raw, module));
    const Value name = keyToValue(context, keyHandle(context, JS_GetModuleName(raw, module)));
    const char* label = isException(meta) ? nullptr : toCString(context, name);
    if (!label)
        return false;
    prepare(context, label, meta);
    freeCString(context, label);
    JS_SetModulePrivateValue(raw, module, JS_TRUE);
    return true;
}

JSModuleDef* moduleOf(Value value) { return static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(raw(value))); }

char* normalizeModule(JSContext* raw, const char* base, const char* name, JSValueConst attributes, void*)
{
    Context* context = contextFor(raw);
    Runtime* runtime = context->runtime;
    if (!runtime->loader.normalize) {
        JS_ThrowReferenceError(raw, "Module imports are unavailable");
        return nullptr;
    }
    Handles handles(runtime);
    char* resolved = runtime->loader.normalize(context, base, name, borrow(&attributes));
    char* result = resolved ? js_strdup(raw, resolved) : nullptr;
    release(resolved);
    return result;
}

JSModuleDef* loadModule(JSContext* raw, const char* name, void*, JSValueConst)
{
    Context* context = contextFor(raw);
    Runtime* runtime = context->runtime;
    if (!runtime->loader.load) {
        JS_ThrowReferenceError(raw, "Module imports are unavailable");
        return nullptr;
    }
    Handles handles(runtime);
    const Value module = runtime->loader.load(context, name);
    return isModule(module) && prepareMeta(context, moduleOf(module)) ? moduleOf(module) : nullptr;
}

JSValue importModule(JSContext* raw, const char* base, const char* specifier, JSValueConst attributes)
{
    Context* context = contextFor(raw);
    Runtime* runtime = context->runtime;
    if (!runtime->loader.import)
        return JS_ThrowReferenceError(raw, "Module imports are unavailable");
    Handles handles(runtime);
    return owned(context, runtime->loader.import(context, base, specifier, borrow(&attributes)));
}

void* scriptCalloc(void* memory, size_t count, size_t size)
{
    if (size && count > ~static_cast<usize>(0) / size)
        return nullptr;
    return static_cast<script::ScriptMemory*>(memory)->allocate(count * size, true);
}

void* scriptMalloc(void* memory, size_t size) { return static_cast<script::ScriptMemory*>(memory)->allocate(size); }
void scriptFree(void* memory, void* pointer) { static_cast<script::ScriptMemory*>(memory)->free(pointer); }
void* scriptRealloc(void* memory, void* pointer, size_t size) { return static_cast<script::ScriptMemory*>(memory)->reallocate(pointer, size); }
size_t scriptUsableSize(const void* pointer) { return script::ScriptMemory::usableSize(pointer); }

constexpr JSMallocFunctions kMallocFunctions { &scriptCalloc, &scriptMalloc, &scriptFree, &scriptRealloc, &scriptUsableSize };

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

    static bool submit(void* opaque, JSJitCompileJob* job) { return static_cast<JitCompileThread*>(opaque)->enqueue(job); }
    static void drain(void* opaque) { static_cast<JitCompileThread*>(opaque)->waitUntilIdle(); }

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

    static void run(void* thread) { static_cast<JitCompileThread*>(thread)->process(); }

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

void collect(Runtime* runtime)
{
    JS_RunGC(runtime->raw);
    runtime->collections = JS_GetGCCount(runtime->raw);
    runtime->collectedSize = memory::stats(Pool::Script).current + runtime->nodeMemory;
    runtime->collectedTime = platform::monotonicMilliseconds();
}

void reportJit(Runtime* runtime, u64 now)
{
    if (now < runtime->nextJitReport)
        return;
    runtime->nextJitReport = now + kJitReportInterval;
    JSJitStats stats {};
    const int supported = JS_GetJitStats(runtime->raw, &stats);
    platform::trace::event("js.jit", platform::trace::navigation(),
        "supported=%d disabled=%d compiled=%u failed=%u entries=%u bailouts=%u field_slow_paths=%u "
        "field_getter_hits=%u field_transitions=%u string_method_hits=%u generated_bytes=%llu background_compiled=%u",
        supported, stats.disabled, stats.compiled, stats.failed, stats.entries, stats.bailouts,
        stats.field_slow_paths, stats.field_getter_hits, stats.field_transitions, stats.string_method_hits,
        static_cast<unsigned long long>(stats.generated_bytes), stats.background_compiled);
}

u8* copyBytes(const u8* bytes, usize size)
{
    auto* copy = static_cast<u8*>(allocate(size));
    if (copy)
        memcpy(copy, bytes, size);
    return copy;
}

int evaluationFlags(CompileKind kind)
{
    return JS_EVAL_FLAG_COMPILE_ONLY | (kind == CompileKind::Module ? JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_DEFER_MODULE_RESOLUTION : JS_EVAL_TYPE_GLOBAL);
}

bool isSerializable(JSValueConst function)
{
    return !JS_IsException(function)
        && !(JS_IsModule(function) && JS_ModuleHasImportAttributes(static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(function))));
}

Value typeErrorValue(Context* context, const char* message) { return throwTypeError(context, "%s", message); }

}

Value localize(uptr slot)
{
    const Cell* cell = reinterpret_cast<const Cell*>(slot);
    return handle(cell->runtime, JS_DupValueRT(cell->runtime->raw, cell->value));
}

void Global::set(Value value)
{
    uptr slot = value.slot;
    if (value.isHandle()) {
        Runtime* runtime = current();
        slot = reinterpret_cast<uptr>(create<Cell>(Cell { JS_DupValueRT(runtime->raw, raw(value)), runtime }));
    }
    reset();
    m_slot = slot;
}

void Global::release()
{
    auto* cell = reinterpret_cast<Cell*>(m_slot);
    m_slot = kUndefined.slot;
    const Cell released = *cell;
    destroy(cell);
    JS_FreeValueRT(released.runtime->raw, released.value);
}

void Weak::set(Value value)
{
    Holder* holder = holderOf(value);
    if (!holder)
        return;
    auto* cell = create<Cell>(Cell { raw(value), holder->record->runtime });
    holder->weak = cell;
    m_slot = reinterpret_cast<uptr>(cell);
}

Weak::~Weak()
{
    if (!m_slot)
        return;
    auto* cell = reinterpret_cast<Cell*>(m_slot);
    if (Holder* holder = holderOf(cell->value))
        holder->weak = nullptr;
    destroy(cell);
}

Scope::Scope(Context* context)
{
    if (context)
        open(context->runtime, context);
}

Scope::Scope(Runtime* runtime)
{
    if (runtime)
        open(runtime, nullptr);
}

void Scope::open(Runtime* runtime, Context*)
{
    m_runtime = runtime;
    const uptr state[] { reinterpret_cast<uptr>(runtime->chunk), runtime->used, reinterpret_cast<uptr>(current()) };
    static_assert(sizeof(state) <= sizeof(m_handles));
    memcpy(m_handles, state, sizeof(state));
    if (current() != runtime)
        setCurrent(runtime);
}

Scope::~Scope()
{
    if (!m_runtime)
        return;
    uptr state[3];
    memcpy(state, m_handles, sizeof(state));
    releaseHandles(m_runtime, reinterpret_cast<HandleChunk*>(state[0]), state[1]);
    auto* previous = reinterpret_cast<Runtime*>(state[2]);
    if (previous != m_runtime)
        setCurrent(previous);
}

Runtime* newRuntime(const RuntimeOptions& options)
{
    pthread_once(&currentOnce, &createCurrentKey);
    auto* runtime = create<Runtime>();
    runtime->opaque = options.opaque;
    if (!runtime->memory.configure(options.worker ? nullptr : options.backingDirectory)
        || !(runtime->raw = JS_NewRuntime2(&kMallocFunctions, &runtime->memory))) {
        destroy(runtime);
        return nullptr;
    }
    runtime->chunk = newChunk(nullptr);
    JS_SetRuntimeOpaque(runtime->raw, runtime);
    JS_SetMemoryLimit(runtime->raw, options.heapLimit);
    if (options.stackSize)
        JS_SetMaxStackSize(runtime->raw, options.stackSize);
    JS_SetHostPromiseRejectionTracker(runtime->raw, &rejected, nullptr);
    JS_SetInterruptHandler(runtime->raw, &interrupted, nullptr);
    JS_SetGCPrologue(runtime->raw, &collectionBegins, nullptr);
    JS_SetModuleLoaderFunc2(runtime->raw, nullptr, &loadModule, nullptr, nullptr);
    JS_SetModuleNormalizeFunc2(runtime->raw, &normalizeModule);
    JS_SetHostImportModuleFunc(runtime->raw, &importModule);
    if (!options.worker) {
        JS_SetGCThreshold(runtime->raw, kCollectionThreshold);
        const JSJitCompileExecutor executor { &JitCompileThread::submit, &JitCompileThread::drain, &JitCompileThread::reallocate, &jitCompileThread };
        JS_SetJitCompileExecutor(runtime->raw, &executor);
    }
    runtime->windowClass = registerClass(runtime, { "Window", nullptr, &kWindowIndices, 1 }, true);
    __atomic_store_n(&firstCustomClass, runtime->windowClass, __ATOMIC_RELAXED);
    runtime->contextClass = registerClass(runtime, { "Context", [](Runtime*, void* context) { destroy(static_cast<Context*>(context)); } }, true);
    setCurrent(runtime);
    return runtime;
}

void freeRuntime(Runtime* runtime)
{
    releaseHandles(runtime, runtime->chunk, 0);
    while (runtime->chunk->previous) {
        runtime->chunk = runtime->chunk->previous;
        releaseHandles(runtime, runtime->chunk, 0);
    }
    runtime->collectionHook = nullptr;
    JS_FreeRuntime(runtime->raw);
    while (HandleChunk* chunk = runtime->chunk) {
        runtime->chunk = chunk->next;
        memory::deallocate(Pool::Script, chunk, sizeof(HandleChunk));
    }
    for (ClassRecord* record : runtime->classes)
        destroy(record);
    if (current() == runtime)
        setCurrent(nullptr);
    destroy(runtime);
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

void setExhaustionHandler(Runtime*, void (*)(void*), void*) { }
void requestInterrupt(Runtime*) { }
void beginInterrupts(Runtime*) { }
void endInterrupts(Runtime*) { }
void setRejectionTracker(Runtime* runtime, void (*callback)(Context*, Value, Value, bool)) { runtime->rejection = callback; }
void setModuleLoader(Runtime* runtime, const ModuleLoader& loader) { runtime->loader = loader; }
void runGarbageCollector(Runtime* runtime) { collect(runtime); }

void requestCollection(Runtime*, bool) { }

void lowMemory(Runtime* runtime)
{
    JS_ReleaseInlineCaches(runtime->raw);
    collect(runtime);
    runtime->memory.reclaim();
}

bool collectClosedPage(Runtime* runtime)
{
    lowMemory(runtime);
    return true;
}

u32 collectionCount(Runtime* runtime) { return JS_GetGCCount(runtime->raw); }
usize heapSize(Runtime*) { return memory::stats(Pool::Script).current; }
void adjustNodeMemory(Runtime* runtime, i64 change) { runtime->nodeMemory = static_cast<usize>(static_cast<i64>(runtime->nodeMemory) + change); }

void runMicrotasks(Runtime* runtime)
{
    Scope scope(runtime);
    while (JS_IsJobPending(runtime->raw)) {
        if (interrupted(runtime->raw, nullptr)) {
            JS_DiscardPendingJobs(runtime->raw, nullptr);
            break;
        }
        JSContext* context = nullptr;
        if (JS_ExecutePendingJob(runtime->raw, &context) < 0 && context)
            JS_FreeValue(context, JS_GetException(context));
    }
}

bool hasPendingJobs(Runtime* runtime) { return JS_IsJobPending(runtime->raw); }

void pumpPlatform(Runtime* runtime)
{
    JS_InstallJitCode(runtime->raw);
    const u64 now = platform::monotonicMilliseconds();
    reportJit(runtime, now);
    const usize size = memory::stats(Pool::Script).current + runtime->nodeMemory;
    const u32 collections = JS_GetGCCount(runtime->raw);
    if (collections != runtime->collections || size < runtime->collectedSize) {
        if (collections != runtime->collections)
            runtime->collectedTime = now;
        runtime->collections = collections;
        runtime->collectedSize = size;
        return;
    }
    if (size - runtime->collectedSize >= kCollectionGrowth && now - runtime->collectedTime >= kCollectionInterval)
        collect(runtime);
}

bool isRunningScript(Runtime* runtime)
{
    constexpr int kMaximumDepth = 64;
    JSValue functions[kMaximumDepth];
    const int count = JS_CaptureStackFunctions(runtime->raw, functions, kMaximumDepth);
    for (int index = 0; index < count; ++index) {
        StackFrame frame;
        JS_DescribeStackFunction(runtime->raw, functions[index], frame.function, sizeof(frame.function), frame.location, sizeof(frame.location));
        if (frame.location[0] && strncmp(frame.location, "matterhorn:", 11) && strncmp(frame.location, "native", 6))
            return true;
    }
    return count == kMaximumDepth;
}

int captureStack(Runtime* runtime, StackFrame* frames, int limit)
{
    Vector<JSValue, Pool::Script> functions;
    functions.resize(static_cast<usize>(limit));
    const int count = JS_CaptureStackFunctions(runtime->raw, functions.data(), limit);
    for (int index = 0; index < count; ++index) {
        StackFrame& frame = frames[index];
        JS_DescribeStackFunction(runtime->raw, functions[index], frame.function, sizeof(frame.function), frame.location, sizeof(frame.location));
        frame.identity = reinterpret_cast<uptr>(JS_VALUE_GET_PTR(functions[index]));
    }
    return count;
}

Context* newContext(Runtime* runtime, void* opaque)
{
    Scope scope(runtime);
    JSContext* raw = JS_NewContext(runtime->raw);
    if (!raw)
        return nullptr;
    auto* context = create<Context>();
    context->runtime = runtime;
    context->raw = raw;
    context->opaque = opaque;
    const Value keeper = attachHolder(context, JS_NewObjectProtoClass(raw, JS_NULL, runtime->contextClass), recordFor(runtime, runtime->contextClass));
    if (isException(keeper)) {
        JS_FreeContext(raw);
        destroy(context);
        return nullptr;
    }
    JS_SetContextOpaque(raw, context);
    setOpaque(keeper, context);
    setClassPrototype(context, runtime->contextClass, keeper);
    JS_AddIntrinsicDOMException(raw);
    return context;
}

bool keepsWindows() { return false; }

Context* newWindowContext(Runtime* runtime, void* opaque, Value, StringView origin)
{
    Context* context = newContext(runtime, opaque);
    if (context)
        JS_SetContextOrigin(context->raw, origin.data(), origin.length());
    return context;
}

Value newWindow(Runtime*) { return kUndefined; }
void releaseWindow(Context*) { }
bool isWindow(Value) { return false; }
bool canAccessWindow(Context*, Value) { return false; }
void setWindowGuard(Runtime*, Value) { }
void fixPrototype(Value) { }

void freeContext(Context* context)
{
    Scope scope(context->runtime);
    context->opaque = nullptr;
    discardMicrotasks(context);
    JS_FreeContext(context->raw);
}

void discardMicrotasks(Context* context) { JS_DiscardPendingJobs(context->runtime->raw, context->raw); }
void* contextOpaque(Context* context) { return context ? context->opaque : nullptr; }
Context* callingContext(Context* context, Context* skip)
{
    return contextFor(skip ? JS_GetCallingScriptContextSkipping(context->raw, skip->raw) : JS_GetCallingScriptContext(context->raw));
}

Context* entryContext(Context* context) { return contextFor(JS_GetEntryScriptContext(context->raw)); }
Context* creationContext(Context* context, Value object) { return contextFor(JS_GetFunctionRealm(context->raw, raw(object))); }
Value globalObject(Context* context) { return handle(context, JS_GetGlobalObject(context->raw)); }

void setIndexedGlobalLookup(Context* context, Value lookup)
{
    const Value global = globalObject(context);
    if (!holderOf(global)) {
        if (JS_SetGlobalObjectClass(context->raw, context->runtime->windowClass) < 0)
            return;
        attachHolder(context, owned(context, global), recordFor(context->runtime, context->runtime->windowClass));
    }
    setSlot(global, kIndexedLookupSlot, lookup);
}

ClassId newClass(Runtime* runtime, const ClassDefinition& definition) { return registerClass(runtime, definition, false); }
void setClassPrototype(Context* context, ClassId id, Value prototype) { JS_SetClassProto(context->raw, id, owned(context, prototype)); }

Value newObjectClass(Context* context, ClassId id)
{
    const Value prototype = handle(context, JS_GetClassProto(context->raw, id));
    return newObjectOfClass(context, isObject(prototype) ? prototype : prototypeOf(context, newObject(context)), id);
}

Value newObjectOfClass(Context* context, Value prototype, ClassId id, void* opaque)
{
    const JSValue wanted = isObject(prototype) ? raw(prototype) : JS_NULL;
    const Value created = attachHolder(context, JS_NewObjectProtoClass(context->raw, wanted, id), recordFor(context->runtime, id));
    if (opaque && !isException(created))
        setOpaque(created, opaque);
    return created;
}

struct QuickKind {
    Global prototype;
    ClassId classId;
};

bool ObjectKind::set(Context*, Value prototype, ClassId id)
{
    reset();
    m_record = mh::js::create<QuickKind>(QuickKind { prototype, id });
    return true;
}

void ObjectKind::reset()
{
    if (m_record)
        destroy(static_cast<QuickKind*>(m_record));
    m_record = nullptr;
}

Value ObjectKind::create(Context* context, void* opaque, Anchor& anchor) const
{
    const auto* kind = static_cast<const QuickKind*>(m_record);
    const Value created = newObjectOfClass(context, kind->prototype, kind->classId, opaque);
    if (!isException(created))
        anchor.set(created);
    return created;
}

void setOpaque(Value value, void* opaque)
{
    if (Holder* holder = holderOf(value))
        holder->opaque = opaque;
}

void* opaque(Value value, ClassId id)
{
    if (!value.isHandle())
        return nullptr;
    const auto* holder = static_cast<const Holder*>(JS_GetOpaque(raw(value), id));
    if (!holder) {
        holder = holderOf(value);
        if (!holder || holder->record->definition.family != id)
            return nullptr;
    }
    return holder->opaque;
}

void* opaqueOrThrow(Context* context, Value value, ClassId id)
{
    if (void* found = opaque(value, id))
        return found;
    throwTypeError(context, "%s object expected", recordFor(context->runtime, id)->definition.name);
    return nullptr;
}

void setSlot(Value target, u32 index, Value value)
{
    Holder* holder = holderOf(target);
    if (!holder)
        return;
    Runtime* runtime = holder->record->runtime;
    const JSValue previous = holder->slots[index];
    holder->slots[index] = JS_DupValueRT(runtime->raw, argument(value));
    handle(runtime, previous);
}

Value slot(Value target, u32 index)
{
    const Holder* holder = holderOf(target);
    if (!holder)
        return kUndefined;
    Runtime* runtime = holder->record->runtime;
    return handle(runtime, JS_DupValueRT(runtime->raw, holder->slots[index]));
}

void Anchor::set(Value value)
{
    reset();
    Runtime* runtime = current();
    m_slot = reinterpret_cast<uptr>(create<Cell>(Cell { JS_DupValueRT(runtime->raw, raw(value)), runtime }));
}

void Anchor::hold()
{
    if (!m_owner)
        return;
    const Cell* cell = reinterpret_cast<const Cell*>(m_slot);
    JS_DupValueRT(cell->runtime->raw, cell->value);
    holderOf(cell->value)->anchor = nullptr;
    m_owner = nullptr;
}

void Anchor::allowCollection(void* owner, void (*callback)(Runtime*, void*))
{
    if (m_owner == owner)
        return;
    const Cell* cell = reinterpret_cast<const Cell*>(m_slot);
    m_owner = owner;
    m_collected = callback;
    holderOf(cell->value)->anchor = this;
    handle(cell->runtime, cell->value);
}

void Anchor::allowExpiry() { }

bool Anchor::isUntouched(uptr&) const { return false; }

void Anchor::reset()
{
    if (!m_slot)
        return;
    auto* cell = reinterpret_cast<Cell*>(m_slot);
    const Cell released = *cell;
    const bool weak = m_owner;
    destroy(cell);
    m_slot = 0;
    m_owner = nullptr;
    if (weak)
        holderOf(released.value)->anchor = nullptr;
    else
        JS_FreeValueRT(released.runtime->raw, released.value);
}

Value newInt32(Context* context, i32 value) { return handle(context, JS_NewInt32(context->raw, value)); }
Value newUint32(Context* context, u32 value) { return handle(context, JS_NewUint32(context->raw, value)); }
Value newInt64(Context* context, i64 value) { return handle(context, JS_NewInt64(context->raw, value)); }
Value newFloat64(Context* context, double value) { return handle(context, JS_NewFloat64(context->raw, value)); }
Value newBigInt64(Context* context, i64 value) { return handle(context, JS_NewBigInt64(context->raw, value)); }
Value newBigUint64(Context* context, u64 value) { return handle(context, JS_NewBigUint64(context->raw, value)); }
Value newString(Context* context, const char* text) { return newStringLen(context, text, strlen(text)); }
Value newStringLen(Context* context, const char* data, usize length) { return handle(context, JS_NewStringLen(context->raw, data, length)); }
Value newStringUtf16(Context* context, const u16* data, usize length) { return handle(context, JS_NewStringUTF16(context->raw, data, length)); }

Value newSymbol(Context* context, const char* description)
{
    if (!strcmp(description, "Symbol.toStringTag"))
        return property(context, property(context, globalObject(context), "Symbol"), "toStringTag");
    return handle(context, JS_NewSymbol(context->raw, description, false));
}

Value newPrivateSymbol(Context* context, const char* description) { return handle(context, JS_NewPrivateSymbol(context->raw, description)); }
Value newObject(Context* context) { return handle(context, JS_NewObject(context->raw)); }
Value newObjectProto(Context* context, Value prototype) { return handle(context, JS_NewObjectProto(context->raw, argument(prototype))); }
Value newArray(Context* context) { return handle(context, JS_NewArray(context->raw)); }

Value newArrayFrom(Context* context, int count, const Value* values)
{
    for (int index = 0; index < count; ++index) {
        if (isException(values[index]))
            return kException;
    }
    RawArguments elements(count, values);
    for (int index = 0; index < count; ++index)
        JS_DupValue(context->raw, elements.values()[index]);
    return handle(context, JS_NewArrayFrom(context->raw, count, elements.values()));
}

Value newError(Context* context) { return handle(context, JS_NewError(context->raw)); }
Value newArrayBufferCopy(Context* context, const u8* bytes, usize length) { return handle(context, JS_NewArrayBufferCopy(context->raw, bytes, length)); }

Value newArrayBuffer(Context* context, u8* bytes, usize length, void (*release)(void*, void*), void* opaque, bool shared)
{
    struct Release {
        void (*function)(void*, void*);
        void* opaque;
    };
    if (!release)
        return handle(context, JS_NewArrayBuffer(context->raw, bytes, length, 0, nullptr, nullptr, shared));
    const auto resize = [](JSRuntime*, void* closure, void* pointer, size_t size) -> void* {
        if (!size) {
            auto* target = static_cast<Release*>(closure);
            target->function(target->opaque, pointer);
            destroy(target);
        }
        return nullptr;
    };
    auto* closure = create<Release>(Release { release, opaque });
    const JSValue buffer = JS_NewArrayBuffer(context->raw, bytes, length, 0, resize, closure, shared);
    if (JS_IsException(buffer)) {
        release(opaque, bytes);
        destroy(closure);
    }
    return handle(context, buffer);
}

Value newUint8ArrayCopy(Context* context, const u8* bytes, usize length) { return handle(context, JS_NewUint8ArrayCopy(context->raw, bytes, length)); }
Value newSettledPromise(Context* context, bool rejected, Value value) { return handle(context, JS_NewSettledPromise(context->raw, rejected, argument(value))); }
Value newWindowProxy(Context* context, Value target, Value handler) { return handle(context, JS_NewWindowProxy(context->raw, raw(target), raw(handler))); }

Value newFunction(Context* context, NativeFunction function, const char* label, int length)
{
    return makeFunction(context, { .generic_magic = &invokeFunction }, JS_CFUNC_generic_magic, reinterpret_cast<void*>(function), label, length, 0);
}

Value newConstructor(Context* context, NativeFunction function, const char* label, int length)
{
    return makeFunction(context, { .constructor_magic = &invokeFunction }, JS_CFUNC_constructor_magic, reinterpret_cast<void*>(function), label, length, 0);
}

Value newFunctionMagic(Context* context, NativeMagicFunction function, const char* label, int length, int magic)
{
    return makeFunction(context, { .generic_magic = &invokeMagic }, JS_CFUNC_generic_magic, reinterpret_cast<void*>(function), label, length, magic);
}

Value newGetter(Context* context, NativeGetter function, const char* label)
{
    return makeFunction(context, { .getter_magic = &invokeGetter }, JS_CFUNC_getter_magic, reinterpret_cast<void*>(function), label, 0, 0);
}

Value newGetterMagic(Context* context, NativeMagicGetter function, const char* label, int magic)
{
    return makeFunction(context, { .getter_magic = &invokeMagicGetter }, JS_CFUNC_getter_magic, reinterpret_cast<void*>(function), label, 0, magic);
}

Value newSetterMagic(Context* context, NativeMagicSetter function, const char* label, int magic)
{
    return makeFunction(context, { .setter_magic = &invokeMagicSetter }, JS_CFUNC_setter_magic, reinterpret_cast<void*>(function), label, 1, magic);
}

Value newFunctionData(Context* context, NativeDataFunction function, const char* label, int length, int magic, int count, const Value* data)
{
    const int index = nativeIndex(context->runtime, reinterpret_cast<void*>(function), 0, 0);
    if (index > 0xffff || count > kInlineArguments)
        return throwInternalError(context, "Too many native functions");
    JSValue values[kInlineArguments + 3] { JS_MKVAL(JS_TAG_INT, magic), JS_MKVAL(JS_TAG_INT, length), JS_MKVAL(JS_TAG_INT, count) };
    for (int position = 0; position < count; ++position)
        values[position + 3] = argument(data[position]);
    return handle(context, JS_NewCFunctionData2(context->raw, &invokeData, label ? label : "", length, index, count + 3, values));
}

void setConstructorPrototype(Context* context, Value constructor, Value prototype) { JS_SetConstructor(context->raw, raw(constructor), raw(prototype)); }

bool isUndefined(Value value) { return value.slot == kUndefined.slot; }
bool isNull(Value value) { return value.slot == kNull.slot; }
bool isString(Value value) { return value.isHandle() && JS_IsString(raw(value)); }
bool isNumber(Value value) { return value.isHandle() && JS_IsNumber(raw(value)); }
bool isSymbol(Value value) { return value.isHandle() && JS_IsSymbol(raw(value)); }
bool isObject(Value value) { return value.isHandle() && JS_IsObject(raw(value)); }
bool isFunction(Context* context, Value value) { return value.isHandle() && JS_IsFunction(context->raw, raw(value)); }
bool isConstructor(Context* context, Value value) { return value.isHandle() && JS_IsConstructor(context->raw, raw(value)); }
bool isArray(Value value) { return value.isHandle() && JS_IsArray(raw(value)); }
bool isError(Value value) { return value.isHandle() && JS_IsError(raw(value)); }
bool isProxy(Value value) { return value.isHandle() && JS_IsProxy(raw(value)); }
bool isModule(Value value) { return value.isHandle() && JS_IsModule(raw(value)); }
bool isArrayBuffer(Value value) { return value.isHandle() && JS_IsArrayBuffer(raw(value)); }
bool isStrictEqual(Context* context, Value left, Value right) { return JS_IsStrictEqual(context->raw, argument(left), argument(right)); }

bool isSame(Value left, Value right)
{
    if (!left.isHandle() || !right.isHandle() || left.slot == right.slot)
        return left.slot == right.slot;
    const JSValue first = raw(left);
    const JSValue second = raw(right);
    if (JS_VALUE_GET_TAG(first) != JS_VALUE_GET_TAG(second))
        return false;
    if (JS_VALUE_HAS_REF_COUNT(first))
        return JS_VALUE_GET_PTR(first) == JS_VALUE_GET_PTR(second);
    return JS_VALUE_GET_TAG(first) == JS_TAG_INT && JS_VALUE_GET_INT(first) == JS_VALUE_GET_INT(second);
}

int toBool(Context* context, Value value) { return value.isHandle() ? JS_ToBool(context->raw, raw(value)) : value.slot ? value.slot == kTrue.slot : -1; }
int toInt32(Context* context, i32* output, Value value) { return isException(value) ? -1 : JS_ToInt32(context->raw, output, raw(value)); }
int toUint32(Context* context, u32* output, Value value) { return isException(value) ? -1 : JS_ToUint32(context->raw, output, raw(value)); }
int toFloat64(Context* context, double* output, Value value) { return isException(value) ? -1 : JS_ToFloat64(context->raw, output, raw(value)); }

int toIndex(Context* context, u64* output, Value value)
{
    uint64_t index = 0;
    const int status = isException(value) ? -1 : JS_ToIndex(context->raw, &index, raw(value));
    *output = index;
    return status;
}

int toBigInt64(Context* context, i64* output, Value value)
{
    int64_t number = 0;
    const int status = isException(value) ? -1 : JS_ToBigInt64(context->raw, &number, raw(value));
    *output = number;
    return status;
}

int toBigUint64(Context* context, u64* output, Value value)
{
    uint64_t number = 0;
    const int status = isException(value) ? -1 : JS_ToBigUint64(context->raw, &number, raw(value));
    *output = number;
    return status;
}

Value toString(Context* context, Value value) { return isException(value) ? kException : handle(context, JS_ToString(context->raw, raw(value))); }
const char* toCString(Context* context, Value value) { return toCStringLen(context, nullptr, value); }
const char* toCStringLen(Context* context, usize* length, Value value) { return toCStringLen2(context, length, value, false); }

const char* toCStringLen2(Context* context, usize* length, Value value, bool surrogates)
{
    return isException(value) ? nullptr : JS_ToCStringLen2(context->raw, length, raw(value), surrogates);
}

const u16* toCStringUtf16(Context* context, usize* length, Value value)
{
    return isException(value) ? nullptr : JS_ToCStringLenUTF16(context->raw, length, raw(value));
}

void freeCString(Context* context, const char* text) { JS_FreeCString(context->raw, text); }
void freeCStringUtf16(Context* context, const u16* text) { JS_FreeCStringUTF16(context->raw, text); }

bool appendText(Context* context, Value value, Vector<char>& output)
{
    usize length = 0;
    const char* text = toCStringLen(context, &length, value);
    if (!text)
        return false;
    output.append(text, length);
    freeCString(context, text);
    return true;
}

int plainNumberCount(Value) { return -1; }
bool plainNumbers(Value, int, double*) { return false; }

Key newKey(Context* context, const char* text) { return keyHandle(context, JS_NewAtom(context->raw, text)); }
Key newKeyLen(Context* context, const char* data, usize length) { return keyHandle(context, JS_NewAtomLen(context->raw, data, length)); }
Key newKeyUint32(Context* context, u32 index) { return keyHandle(context, JS_NewAtomUInt32(context->raw, index)); }
Key valueToKey(Context* context, Value value) { return isException(value) ? kNoKey : keyHandle(context, JS_ValueToAtom(context->raw, raw(value))); }
Value keyToValue(Context* context, Key key) { return handle(context, JS_AtomToValue(context->raw, atomOf(key))); }
bool isArrayIndex(Context* context, u32* index, Key key) { return JS_AtomIsArrayIndex(context->raw, index, atomOf(key)); }
bool sameKey(Key left, Key right) { return left.slot == right.slot; }

Value property(Context* context, Value target, Key key)
{
    return isException(target) || !key ? kException : handle(context, JS_GetProperty(context->raw, raw(target), atomOf(key)));
}

Value property(Context* context, Value target, const char* label)
{
    return isException(target) ? kException : handle(context, JS_GetPropertyStr(context->raw, raw(target), label));
}

Value element(Context* context, Value target, u32 index)
{
    return isException(target) ? kException : handle(context, JS_GetPropertyUint32(context->raw, raw(target), index));
}

bool elementNumber(Context* context, Value target, u32 index, double* output)
{
    if (isException(target))
        return false;
    const JSValue found = JS_GetPropertyUint32(context->raw, raw(target), index);
    const int status = JS_ToFloat64(context->raw, output, found);
    JS_FreeValue(context->raw, found);
    return status >= 0;
}

int setProperty(Context* context, Value target, Key key, Value value)
{
    return isException(target) || isException(value) || !key ? -1 : JS_SetProperty(context->raw, raw(target), atomOf(key), owned(context, value));
}

int setProperty(Context* context, Value target, const char* label, Value value)
{
    return isException(target) || isException(value) ? -1 : JS_SetPropertyStr(context->raw, raw(target), label, owned(context, value));
}

int setElement(Context* context, Value target, u32 index, Value value)
{
    return isException(target) || isException(value) ? -1 : JS_SetPropertyUint32(context->raw, raw(target), index, owned(context, value));
}

int hasProperty(Context* context, Value target, Key key) { return isException(target) || !key ? -1 : JS_HasProperty(context->raw, raw(target), atomOf(key)); }

int defineValue(Context* context, Value target, Key key, Value value, int flags)
{
    return isException(target) || isException(value) || !key ? -1 : JS_DefinePropertyValue(context->raw, raw(target), atomOf(key), owned(context, value), flags);
}

int defineValue(Context* context, Value target, const char* label, Value value, int flags)
{
    return isException(target) || isException(value) ? -1 : JS_DefinePropertyValueStr(context->raw, raw(target), label, owned(context, value), flags);
}

int defineElement(Context* context, Value target, u32 index, Value value, int flags)
{
    return isException(target) || isException(value) ? -1 : JS_DefinePropertyValueUint32(context->raw, raw(target), index, owned(context, value), flags);
}

int defineAccessor(Context* context, Value target, Key key, Value getter, Value setter, int flags)
{
    if (isException(target) || isException(getter) || isException(setter) || !key)
        return -1;
    return JS_DefinePropertyGetSet(context->raw, raw(target), atomOf(key), owned(context, getter), owned(context, setter), flags);
}

static Value replaceLazyValue(Context* context, Value, int count, Value* arguments, int flags, Value* data)
{
    const Value value = count ? arguments[0] : call(context, data[2], kUndefined, 0, nullptr);
    if (isException(value))
        return value;
    const Key name = valueToKey(context, data[1]);
    return defineValue(context, data[0], name, value, flags) < 0 ? kException : count ? kUndefined : value;
}

int defineLazyValue(Context* context, Value target, Key name, Value factory, int flags)
{
    const Value data[] { target, keyToValue(context, name), factory };
    const Value getter = newFunctionData(context, replaceLazyValue, "", 0, flags, 3, data);
    const Value setter = newFunctionData(context, replaceLazyValue, "", 1, flags, 3, data);
    return defineAccessor(context, target, name, getter, setter, flags & (kConfigurable | kEnumerable));
}

Value copyObject(Context* context, Value source)
{
    if (!isObject(source))
        return kException;
    const Value copy = newObjectProto(context, prototypeOf(context, source));
    JSPropertyEnum* entries = nullptr;
    uint32_t count = 0;
    if (isException(copy) || JS_GetOwnPropertyNames(context->raw, &entries, &count, raw(source), JS_GPN_STRING_MASK | JS_GPN_SYMBOL_MASK) < 0)
        return kException;
    bool copied = true;
    for (uint32_t index = 0; index < count && copied; ++index) {
        JSPropertyDescriptor descriptor;
        copied = JS_GetOwnProperty(context->raw, &descriptor, raw(source), entries[index].atom) > 0;
        if (!copied)
            break;
        copied = JS_DefineProperty(context->raw, raw(copy), entries[index].atom, descriptor.value, descriptor.getter, descriptor.setter,
            descriptor.flags | JS_PROP_HAS_CONFIGURABLE | JS_PROP_HAS_ENUMERABLE
                | (descriptor.flags & JS_PROP_GETSET ? JS_PROP_HAS_GET | JS_PROP_HAS_SET : JS_PROP_HAS_VALUE | JS_PROP_HAS_WRITABLE)) >= 0;
        JS_FreeValue(context->raw, descriptor.value);
        JS_FreeValue(context->raw, descriptor.getter);
        JS_FreeValue(context->raw, descriptor.setter);
    }
    JS_FreePropertyEnum(context->raw, entries, count);
    return copied ? copy : kException;
}

int ownProperty(Context* context, Property* output, Value target, Key key)
{
    if (!isObject(target) || !key)
        return -1;
    JSPropertyDescriptor descriptor;
    const int found = JS_GetOwnProperty(context->raw, &descriptor, raw(target), atomOf(key));
    if (found <= 0)
        return found;
    output->flags = (descriptor.flags & kOpenProperty) | (descriptor.flags & JS_PROP_GETSET ? kAccessor : 0);
    output->value = handle(context, descriptor.value);
    output->getter = handle(context, descriptor.getter);
    output->setter = handle(context, descriptor.setter);
    return found;
}

Value prototypeOf(Context* context, Value target) { return isObject(target) ? handle(context, JS_GetPrototype(context->raw, raw(target))) : kNull; }

int length(Context* context, Value target, i64* output)
{
    int64_t size = 0;
    const int status = isException(target) ? -1 : JS_GetLength(context->raw, raw(target), &size);
    *output = size;
    return status;
}

int preventExtensions(Context* context, Value target) { return isException(target) ? -1 : JS_PreventExtensions(context->raw, raw(target)); }
int freezeObject(Context* context, Value target) { return isException(target) ? -1 : JS_FreezeObject(context->raw, raw(target)); }

Value call(Context* context, Value function, Value self, int count, const Value* arguments)
{
    if (isException(function))
        return kException;
    RawArguments values(count, arguments);
    return handle(context, JS_Call(context->raw, raw(function), argument(self), count, values.values()));
}

Value construct(Context* context, Value function, int count, const Value* arguments)
{
    if (!isConstructor(context, function))
        return typeErrorValue(context, "not a constructor");
    RawArguments values(count, arguments);
    return handle(context, JS_CallConstructor(context->raw, raw(function), count, values.values()));
}

Value throwValue(Context* context, Value value) { return handle(context, JS_Throw(context->raw, JS_DupValue(context->raw, argument(value)))); }

#define MH_DEFINE_THROW(function, factory)                    \
    Value function(Context* context, const char* format, ...) \
    {                                                         \
        char message[512];                                    \
        va_list arguments;                                    \
        va_start(arguments, format);                          \
        vsnprintf(message, sizeof(message), format, arguments); \
        va_end(arguments);                                    \
        factory(context->raw, "%s", message);                 \
        return kException;                                    \
    }

MH_DEFINE_THROW(throwTypeError, JS_ThrowTypeError)
MH_DEFINE_THROW(throwRangeError, JS_ThrowRangeError)
MH_DEFINE_THROW(throwReferenceError, JS_ThrowReferenceError)
MH_DEFINE_THROW(throwSyntaxError, JS_ThrowSyntaxError)
MH_DEFINE_THROW(throwInternalError, JS_ThrowInternalError)
MH_DEFINE_THROW(throwPlainError, JS_ThrowPlainError)

#undef MH_DEFINE_THROW

Value throwDOMException(Context* context, const char* label, const char* format, ...)
{
    char message[512];
    va_list arguments;
    va_start(arguments, format);
    vsnprintf(message, sizeof(message), format, arguments);
    va_end(arguments);
    JS_ThrowDOMException(context->raw, label, "%s", message);
    return kException;
}

Value throwOutOfMemory(Context* context)
{
    JS_ThrowOutOfMemory(context->raw);
    return kException;
}

Value takeException(Context* context) { return handle(context, JS_GetException(context->raw)); }
static u32 trailingNumber(StringView text, usize& end)
{
    usize begin = end;
    while (begin && text[begin - 1] >= '0' && text[begin - 1] <= '9')
        --begin;
    u32 number = 0;
    for (usize index = begin; index < end; ++index)
        number = number * 10 + static_cast<u32>(text[index] - '0');
    end = begin;
    return number;
}

static void parseErrorSite(StringView stack, ErrorSite& site)
{
    usize end = 0;
    while (end < stack.length() && stack[end] != '\n')
        ++end;
    if (end && stack[end - 1] == ')')
        --end;
    const usize limit = end;
    const u32 last = trailingNumber(stack, end);
    if (end == limit || !end || stack[end - 1] != ':')
        return;
    usize position = end - 1;
    const u32 first = trailingNumber(stack, position);
    const bool hasColumn = position != end - 1 && position && stack[position - 1] == ':';
    const usize nameEnd = hasColumn ? position - 1 : end - 1;
    usize begin = nameEnd;
    while (begin && stack[begin - 1] != '(' && stack[begin - 1] != ' ')
        --begin;
    site.file.append(stack.data() + begin, nameEnd - begin);
    site.line = hasColumn ? first : last;
    site.column = hasColumn ? last : 0;
}

void locateError(Context* context, Value error, ErrorSite& site)
{
    site.message.append("Uncaught ", 9);
    if (!appendText(context, error, site.message))
        takeException(context);
    if (!isError(error))
        return;
    const Value stack = property(context, error, "stack");
    Vector<char> text;
    if (isException(stack) || (isString(stack) && !appendText(context, stack, text)))
        takeException(context);
    parseErrorSite(StringView(text.data(), text.size()), site);
}

bool hasException(Context* context) { return JS_HasException(context->raw); }

u8* arrayBufferBytes(Context* context, usize* length, Value value)
{
    static u8 empty;
    *length = 0;
    if (!isArrayBuffer(value)) {
        throwTypeError(context, "ArrayBuffer expected");
        return nullptr;
    }
    if (u8* bytes = JS_GetArrayBuffer(context->raw, length, raw(value)))
        return bytes;
    return JS_HasException(context->raw) ? nullptr : &empty;
}

u8* bufferSource(Context* context, usize* length, Value value, bool writable)
{
    return JS_GetBufferSource(context->raw, length, argument(value), writable);
}

Value typedArrayBuffer(Context* context, Value value, usize* offset, usize* length, usize* elementSize)
{
    return handle(context, JS_GetTypedArrayBuffer(context->raw, argument(value), offset, length, elementSize));
}

TypedArrayKind typedArrayKind(Value value) { return value.isHandle() ? static_cast<TypedArrayKind>(JS_GetTypedArrayType(raw(value))) : TypedArrayKind::None; }

void detachArrayBuffer(Context* context, Value value)
{
    if (isArrayBuffer(value))
        JS_DetachArrayBuffer(context->raw, raw(value));
}

void detachArrayBuffer(Runtime* runtime, Value value)
{
    if (isArrayBuffer(value))
        JS_DetachArrayBufferRT(runtime->raw, raw(value));
}

bool canTransferArrayBuffer(Value value) { return isArrayBuffer(value) && JS_CanTransferArrayBuffer(raw(value)); }

void preventArrayBufferTransfer(Context*, Value value)
{
    if (isArrayBuffer(value))
        JS_PreventArrayBufferTransfer(raw(value));
}

Value compile(Context* context, const char* text, usize length, const char* label, CompileKind kind, bool native, CodeCache* cache)
{
    if (cache && cache->bytes) {
        const JSValue cached = JS_ReadObject(context->raw, cache->bytes, cache->size, JS_READ_OBJ_BYTECODE | JS_READ_OBJ_DEFER_MODULE_RESOLUTION);
        if (!JS_IsException(cached))
            return handle(context, cached);
        JS_FreeValue(context->raw, JS_GetException(context->raw));
        cache->rejected = true;
    }
    return handle(context, JS_Eval(context->raw, text, length, label, evaluationFlags(kind) | (native ? JS_EVAL_FLAG_NATIVE_CODE : 0)));
}

u8* createCodeCache(Context* context, usize* size, Value code)
{
    *size = 0;
    if (isException(code) || !isSerializable(raw(code)))
        return nullptr;
    u8* bytes = JS_WriteObject(context->raw, size, raw(code), JS_WRITE_OBJ_BYTECODE);
    if (!bytes)
        return nullptr;
    u8* copy = copyBytes(bytes, *size);
    js_free(context->raw, bytes);
    return copy;
}

Value evaluateCompiled(Context* context, Value code)
{
    if (isException(code) || (isModule(code) && !prepareMeta(context, moduleOf(code))))
        return kException;
    return handle(context, JS_EvalFunction(context->raw, owned(context, code)));
}

Value evaluate(Context* context, const char* source, usize length, const char* label, bool native)
{
    if (native) {
        for (const CompiledBuiltin& builtin : kCompiledBuiltins) {
            if (!strcmp(builtin.name, label))
                return evaluateCompiled(context, handle(context, JS_ReadObject(context->raw, reinterpret_cast<const u8*>(builtin.bytes), builtin.size, JS_READ_OBJ_BYTECODE)));
        }
    }
    return evaluateCompiled(context, compile(context, source, length, label, CompileKind::Classic, native));
}

int linkModule(Context* context, Value module)
{
    if (isModule(module) && !prepareMeta(context, moduleOf(module)))
        return -1;
    return JS_LinkModule(context->raw, argument(module));
}

static int evaluateValueModule(JSContext* raw, JSModuleDef* module)
{
    return JS_SetModuleExport(raw, module, "default", JS_GetModulePrivateValue(raw, module));
}

Value valueModule(Context* context, const char* label, Value value)
{
    JSModuleDef* module = JS_NewCModule(context->raw, label, &evaluateValueModule);
    if (!module || JS_AddModuleExport(context->raw, module, "default") < 0
        || JS_SetModulePrivateValue(context->raw, module, owned(context, value)) < 0)
        return kException;
    return handle(context, JS_DupValue(context->raw, JS_MKPTR(JS_TAG_MODULE, module)));
}

Value moduleNamespace(Context* context, Value module)
{
    if (!isModule(module))
        return typeErrorValue(context, "Module expected");
    return handle(context, JS_GetModuleNamespace(context->raw, moduleOf(module)));
}

Value moduleRequests(Context* context, Value module)
{
    if (!isModule(module))
        return typeErrorValue(context, "Module expected");
    return handle(context, JS_GetModuleRequests(context->raw, moduleOf(module)));
}

u8* compileDetached(const char* source, usize length, const char* label, CompileKind kind, usize* size)
{
    *size = 0;
    JSRuntime* runtime = JS_NewRuntime();
    if (!runtime)
        return nullptr;
    u8* result = nullptr;
    JS_SetMaxStackSize(runtime, script::ScriptRuntime::kStackLimit);
    JS_SetGCThreshold(runtime, ~static_cast<size_t>(0));
    if (JSContext* context = JS_NewContextRaw(runtime)) {
        JS_AddIntrinsicEval(context);
        JS_AddIntrinsicRegExpCompiler(context);
        const JSValue function = JS_Eval(context, source, length, label, evaluationFlags(kind));
        if (isSerializable(function)) {
            if (u8* bytes = JS_WriteObject(context, size, function, JS_WRITE_OBJ_BYTECODE)) {
                result = copyBytes(bytes, *size);
                js_free(context, bytes);
            }
        }
        JS_FreeValue(context, function);
        JS_FreeContext(context);
    }
    JS_FreeRuntime(runtime);
    return result;
}

Value parseJson(Context* context, const char* text, usize length, const char* label) { return handle(context, JS_ParseJSON(context->raw, text, length, label)); }

u8* serialize(Context* context, usize* size, Value value)
{
    *size = 0;
    if (isException(value))
        return nullptr;
    u8* bytes = JS_WriteObject(context->raw, size, raw(value), JS_WRITE_OBJ_REFERENCE);
    if (!bytes)
        return nullptr;
    u8* copy = copyBytes(bytes, *size);
    js_free(context->raw, bytes);
    return copy;
}

bool canDeserialize(Context* context, const u8* bytes, usize size)
{
    size_t length = 0;
    u8* sample = JS_WriteObject(context->raw, &length, JS_UNDEFINED, JS_WRITE_OBJ_REFERENCE);
    const bool known = sample && length && size && bytes[0] == sample[0];
    js_free(context->raw, sample);
    return known;
}

Value deserialize(Context* context, const u8* bytes, usize size) { return handle(context, JS_ReadObject(context->raw, bytes, size, JS_READ_OBJ_REFERENCE)); }

void enqueueMicrotask(Context* context, Value function)
{
    JSValue value = raw(function);
    JS_EnqueueJob(context->raw, [](JSContext* raw, int, JSValueConst* arguments) { return JS_Call(raw, arguments[0], JS_UNDEFINED, 0, nullptr); }, 1, &value);
}

void* allocate(usize size) { return malloc(size); }
void* reallocate(void* pointer, usize size) { return realloc(pointer, size); }
void release(void* pointer) { free(pointer); }

}
