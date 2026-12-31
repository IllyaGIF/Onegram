#include "wasm/wasm_js.h"
#include "wasm/wasm_vm.h"

#include <pthread.h>
#include "js/js.h"
#include <stdio.h>
#include <string.h>

namespace mh::wasm {

namespace {

struct RuntimeClasses {
    js::Runtime* runtime { nullptr };
    js::ClassId moduleId { 0 };
    js::ClassId instanceId { 0 };
    js::ClassId memoryId { 0 };
    js::ClassId tableId { 0 };
    js::ClassId globalId { 0 };
};

constexpr usize kMaxTrackedRuntimes = 32;
pthread_mutex_t g_classesMutex = PTHREAD_MUTEX_INITIALIZER;
RuntimeClasses g_runtimeClasses[kMaxTrackedRuntimes] {};

struct JsModuleHandle {
    Ref<Module> module;
};

struct JsMemoryHandle : MemoryGrowthObserver {
    Ref<Memory> memory;
    js::Runtime* runtime { nullptr };
    js::Weak object;
    bool hasBuffer { false };
};

struct JsTableHandle {
    Ref<Table> table;
    js::Runtime* runtime { nullptr };
    js::Weak object;
};

enum TableSlot : u32 {
    kTableValues,
    kTableInstances,
    kTableSlots,
};

struct Activation {
    js::Context* context { nullptr };
    bool threwException { false };
};

struct JsGlobalHandle {
    Ref<Global> global;
    js::Runtime* runtime { nullptr };
};

struct JsInstanceHandle {
    Ref<Instance> instance;
    js::Runtime* runtime { nullptr };
    js::Weak object;
    u32 functionCount { 0 };
    u32 memoryCount { 0 };
    u32 tableCount { 0 };
};

enum InstanceSlot : u32 {
    kInstanceExports,
    kInstanceFunctions,
    kInstanceMemories,
    kInstanceTables,
    kInstanceSlots,
};

void releaseWasmBuffer(void* opaque, void*)
{
    auto adopted = Ref<Memory>::adopt(static_cast<Memory*>(opaque));
}

template <typename Handle> void finalizeHandle(js::Runtime*, void* opaque)
{
    auto* handle = static_cast<Handle*>(opaque);
    destroyAt(handle);
    memory::deallocate(Pool::Script, handle, sizeof(Handle));
}

void invalidateMemoryBuffer(MemoryGrowthObserver& observer)
{
    auto& handle = static_cast<JsMemoryHandle&>(observer);
    js::Scope scope(handle.runtime);
    js::Value object = handle.object.get();
    if (js::isUndefined(object) || js::isUndefined(js::slot(object, 0)))
        return;
    if (!handle.memory->limits().isShared)
        js::detachArrayBuffer(handle.runtime, js::slot(object, 0));
    js::setSlot(object, 0, js::kUndefined);
}

void finalizeMemory(js::Runtime* runtime, void* opaque)
{
    auto* handle = static_cast<JsMemoryHandle*>(opaque);
    handle->memory->removeGrowthObserver(*handle);
    if (handle->hasBuffer)
        handle->memory->retainUnobservedViews();
    finalizeHandle<JsMemoryHandle>(runtime, opaque);
}

void finalizeTable(js::Runtime* runtime, void* opaque)
{
    static_cast<JsTableHandle*>(opaque)->table->setHolder(nullptr);
    finalizeHandle<JsTableHandle>(runtime, opaque);
}

js::Value newInternalList(js::Context* ctx)
{
    return js::newObjectProto(ctx, js::kNull);
}

js::Value instanceObject(const Instance& instance)
{
    return static_cast<JsInstanceHandle*>(instance.hostContext())->object.get();
}

void storeReferencedInstances(js::Context* ctx, js::Value tableObject, const Table& table)
{
    js::Value list = newInternalList(ctx);
    const auto& instances = table.referencedInstances();
    for (usize i = 0; i < instances.size(); ++i)
        js::setElement(ctx, list, static_cast<u32>(i), instanceObject(*instances[i]));
    js::setSlot(tableObject, kTableInstances, list);
}

void retainInstanceInTable(js::Context* ctx, Table& table, Instance& instance)
{
    if (!table.addReferencedInstance(instance))
        return;
    js::Value tableObject = static_cast<JsTableHandle*>(table.holder())->object.get();
    if (table.pruneReferencedInstances()) {
        table.addReferencedInstance(instance);
        storeReferencedInstances(ctx, tableObject, table);
        return;
    }
    const u32 index = static_cast<u32>(table.referencedInstances().size() - 1);
    js::setElement(ctx, js::slot(tableObject, kTableInstances), index, instanceObject(instance));
}

void retainInTable(void* activation, Table& table, Instance& instance)
{
    retainInstanceInTable(static_cast<Activation*>(activation)->context, table, instance);
}

bool shouldContinue(void* opaque)
{
    auto& activation = *static_cast<Activation*>(opaque);
    js::Scope scope(activation.context);
    activation.threwException = js::isException(js::evaluate(activation.context, "0", 1, "<wasm-interrupt>", true));
    return !activation.threwException;
}

RuntimeClasses getOrRegisterClasses(js::Runtime* runtime)
{
    pthread_mutex_lock(&g_classesMutex);
    usize freeSlot = kMaxTrackedRuntimes;
    for (usize i = 0; i < kMaxTrackedRuntimes; ++i) {
        if (g_runtimeClasses[i].runtime == runtime) {
            RuntimeClasses copy = g_runtimeClasses[i];
            pthread_mutex_unlock(&g_classesMutex);
            return copy;
        }
        if (!g_runtimeClasses[i].runtime && freeSlot == kMaxTrackedRuntimes)
            freeSlot = i;
    }

    RuntimeClasses entry {};
    entry.runtime = runtime;
    entry.moduleId = js::newClass(runtime, { "WebAssembly.Module", &finalizeHandle<JsModuleHandle> });
    entry.instanceId = js::newClass(runtime, { "WebAssembly.Instance", &finalizeHandle<JsInstanceHandle>, nullptr, kInstanceSlots });
    entry.memoryId = js::newClass(runtime, { "WebAssembly.Memory", &finalizeMemory, nullptr, 1 });
    entry.tableId = js::newClass(runtime, { "WebAssembly.Table", &finalizeTable, nullptr, kTableSlots });
    entry.globalId = js::newClass(runtime, { "WebAssembly.Global", &finalizeHandle<JsGlobalHandle>, nullptr, 1 });

    if (freeSlot < kMaxTrackedRuntimes)
        g_runtimeClasses[freeSlot] = entry;

    pthread_mutex_unlock(&g_classesMutex);
    return entry;
}

js::Value throwWasmError(js::Context* ctx, const Error& err)
{
    const char* ctorName = "RuntimeError";
    if (err.kind == ErrorKind::Compile)
        ctorName = "CompileError";
    else if (err.kind == ErrorKind::Link)
        ctorName = "LinkError";

    js::Value global = js::globalObject(ctx);
    js::Value wasmNs = js::property(ctx, global, "WebAssembly");
    if (js::isObject(wasmNs)) {
        js::Value ctor = js::property(ctx, wasmNs, ctorName);
        if (js::isConstructor(ctx, ctor)) {
            js::Value msg = js::newString(ctx, err.message[0] ? err.message : "WebAssembly error");
            js::Value errObj = js::construct(ctx, ctor, 1, &msg);
            if (!js::isException(errObj))
                return js::throwValue(ctx, errObj);
            return js::kException;
        }
    } else {
    }
    return js::throwPlainError(ctx, "%s", err.message[0] ? err.message : "WebAssembly error");
}

bool extractBufferSource(js::Context* ctx, js::Value source, const u8*& bytes, usize& length)
{
    bytes = js::bufferSource(ctx, &length, source, false);
    return bytes != nullptr;
}

const char* externalKindString(ExternalKind kind)
{
    switch (kind) {
    case ExternalKind::Function: return "function";
    case ExternalKind::Table: return "table";
    case ExternalKind::Memory: return "memory";
    case ExternalKind::Global: return "global";
    }
    return "function";
}

bool parseValTypeName(const char* str, ValType& out)
{
    if (!str)
        return false;
    if (strcmp(str, "i32") == 0) { out = ValType::I32; return true; }
    if (strcmp(str, "i64") == 0) { out = ValType::I64; return true; }
    if (strcmp(str, "f32") == 0) { out = ValType::F32; return true; }
    if (strcmp(str, "f64") == 0) { out = ValType::F64; return true; }
    if (strcmp(str, "anyfunc") == 0 || strcmp(str, "funcref") == 0) { out = ValType::FuncRef; return true; }
    if (strcmp(str, "externref") == 0) { out = ValType::ExternRef; return true; }
    return false;
}

bool jsToWasmValue(js::Context* ctx, js::Value jsVal, ValType type, Value& out)
{
    switch (type) {
    case ValType::I32: {
        int32_t v = 0;
        if (js::toInt32(ctx, &v, jsVal) < 0)
            return false;
        out = Value::makeI32(static_cast<u32>(v));
        return true;
    }
    case ValType::I64: {
        int64_t v = 0;
        if (js::toBigInt64(ctx, &v, jsVal) < 0)
            return false;
        out = Value::makeI64(static_cast<u64>(v));
        return true;
    }
    case ValType::F32: {
        double d = 0;
        if (js::toFloat64(ctx, &d, jsVal) < 0)
            return false;
        out = Value::makeF32(static_cast<float>(d));
        return true;
    }
    case ValType::F64: {
        double d = 0;
        if (js::toFloat64(ctx, &d, jsVal) < 0)
            return false;
        out = Value::makeF64(d);
        return true;
    }
    case ValType::FuncRef:
    case ValType::ExternRef: {
        if (js::isNull(jsVal) || js::isUndefined(jsVal))
            out = Value::makeRef(kNullRef);
        else
            out = Value::makeRef(1);
        return true;
    }
    case ValType::V128:
        js::throwTypeError(ctx, "v128 values cannot cross JS boundary");
        return false;
    default:
        out = Value::makeI32(0);
        return true;
    }
}

js::Value wasmToJsValue(js::Context* ctx, const Value& val, ValType type)
{
    switch (type) {
    case ValType::I32:
        return js::newInt32(ctx, static_cast<int32_t>(val.i32_));
    case ValType::I64:
        return js::newBigInt64(ctx, static_cast<int64_t>(val.i64_));
    case ValType::F32:
        return js::newFloat64(ctx, static_cast<double>(val.f32_));
    case ValType::F64:
        return js::newFloat64(ctx, val.f64_);
    case ValType::FuncRef:
    case ValType::ExternRef:
        return val.ref_ == kNullRef ? js::kNull : js::kUndefined;
    case ValType::V128:
        return js::throwTypeError(ctx, "v128 values cannot cross JS boundary");
    default:
        return js::kUndefined;
    }
}

js::Value wrapModuleObject(js::Context* ctx, Ref<Module> mod)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    js::Value obj = js::newObjectClass(ctx, cls.moduleId);
    if (js::isException(obj))
        return obj;
    auto* handle = constructAt<JsModuleHandle>(memory::allocate(Pool::Script, sizeof(JsModuleHandle)));
    handle->module = move(mod);
    js::setOpaque(obj, handle);
    return obj;
}

js::Value wrapMemoryObject(js::Context* ctx, Ref<Memory> mem)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    js::Value obj = js::newObjectClass(ctx, cls.memoryId);
    if (js::isException(obj))
        return obj;
    auto* handle = constructAt<JsMemoryHandle>(memory::allocate(Pool::Script, sizeof(JsMemoryHandle)));
    handle->memory = move(mem);
    handle->runtime = js::runtimeOf(ctx);
    handle->didGrow = &invalidateMemoryBuffer;
    handle->memory->addGrowthObserver(*handle);
    handle->object.set(obj);
    js::setOpaque(obj, handle);
    return obj;
}

js::Value wrapTableObject(js::Context* ctx, Ref<Table> tbl)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    js::Value obj = js::newObjectClass(ctx, cls.tableId);
    if (js::isException(obj))
        return obj;
    auto* handle = constructAt<JsTableHandle>(memory::allocate(Pool::Script, sizeof(JsTableHandle)));
    handle->table = move(tbl);
    handle->runtime = js::runtimeOf(ctx);
    handle->table->setHolder(handle);
    handle->object.set(obj);
    js::setSlot(obj, kTableValues, newInternalList(ctx));
    js::setSlot(obj, kTableInstances, newInternalList(ctx));
    js::setOpaque(obj, handle);
    return obj;
}

js::Value wrapGlobalObject(js::Context* ctx, Ref<Global> glb)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    js::Value obj = js::newObjectClass(ctx, cls.globalId);
    if (js::isException(obj))
        return obj;
    auto* handle = constructAt<JsGlobalHandle>(memory::allocate(Pool::Script, sizeof(JsGlobalHandle)));
    handle->global = move(glb);
    handle->runtime = js::runtimeOf(ctx);
    js::setOpaque(obj, handle);
    return obj;
}

bool callJsImportedFunction(void* hostContext, void* activationPointer, u32 importIndex, const FuncType& sig, const Value* args, Value* results, Error& error)
{
    auto* handle = static_cast<JsInstanceHandle*>(hostContext);
    auto& activation = *static_cast<Activation*>(activationPointer);
    if (importIndex >= handle->functionCount) {
        error.set(ErrorKind::Runtime, "Invalid host function import binding");
        return false;
    }
    js::Context* ctx = activation.context;
    js::Value fn = js::element(ctx, js::slot(handle->object.get(), kInstanceFunctions), importIndex);

    for (usize i = 0; i < sig.params.size() + sig.results.size(); ++i) {
        ValType type = i < sig.params.size() ? sig.params[i] : sig.results[i - sig.params.size()];
        if (type == ValType::V128) {
            js::throwTypeError(ctx, "v128 values cannot cross JS boundary");
            activation.threwException = true;
            error.set(ErrorKind::Runtime, "Imported JavaScript function uses v128");
            return false;
        }
    }

    Vector<js::Value, Pool::Script> jsArgs;
    jsArgs.reserve(sig.params.size());
    for (usize i = 0; i < sig.params.size(); ++i)
        jsArgs.push(wasmToJsValue(ctx, args[i], sig.params[i]));

    js::Value ret = js::call(ctx, fn, js::kUndefined, static_cast<int>(jsArgs.size()), jsArgs.data());

    if (js::isException(ret)) {
        activation.threwException = true;
        error.set(ErrorKind::Runtime, "Imported JavaScript function threw an exception");
        return false;
    }

    if (sig.results.size() == 1) {
        if (!jsToWasmValue(ctx, ret, sig.results[0], results[0])) {
            activation.threwException = true;
            error.set(ErrorKind::Runtime, "Failed converting JS return value to WebAssembly result");
            return false;
        }
    } else if (sig.results.size() > 1) {
        for (usize i = 0; i < sig.results.size(); ++i) {
            js::Value elem = js::element(ctx, ret, static_cast<uint32_t>(i));
            bool ok = !js::isException(elem) && jsToWasmValue(ctx, elem, sig.results[i], results[i]);
            if (!ok) {
                activation.threwException = true;
                error.set(ErrorKind::Runtime, "Failed converting multi-value JS return to WebAssembly");
                return false;
            }
        }
    }

    return true;
}

js::Value callExportedWasmFunction(js::Context* ctx, js::Value, int argc, js::Value* argv, int magic, js::Value* funcData)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* instHandle = static_cast<JsInstanceHandle*>(js::opaqueOrThrow(ctx, funcData[0], cls.instanceId));
    if (!instHandle || !instHandle->instance)
        return js::kException;

    u32 funcIndex = static_cast<u32>(magic);
    const FuncType* sig = instHandle->instance->module().funcSignature(funcIndex);
    if (!sig)
        return js::throwTypeError(ctx, "Invalid WebAssembly function index");

    for (usize i = 0; i < sig->params.size(); ++i) {
        if (sig->params[i] == ValType::V128)
            return js::throwTypeError(ctx, "v128 parameters cannot cross JS boundary");
    }
    for (usize i = 0; i < sig->results.size(); ++i) {
        if (sig->results[i] == ValType::V128)
            return js::throwTypeError(ctx, "v128 results cannot cross JS boundary");
    }

    Vector<Value, Pool::Script> wasmArgs;
    wasmArgs.resize(sig->params.size());
    for (usize i = 0; i < sig->params.size(); ++i) {
        js::Value arg = (static_cast<int>(i) < argc) ? argv[i] : js::kUndefined;
        if (!jsToWasmValue(ctx, arg, sig->params[i], wasmArgs[i]))
            return js::kException;
    }

    Vector<Value, Pool::Script> wasmResults;
    wasmResults.resize(sig->results.size());

    Activation activation { ctx };
    Error err;
    const bool ok = instHandle->instance->invoke(
        &activation,
        funcIndex,
        wasmArgs.data(),
        static_cast<u32>(wasmArgs.size()),
        wasmResults.data(),
        static_cast<u32>(wasmResults.size()),
        err);

    if (!ok) {
        if (activation.threwException && js::hasException(ctx))
            return js::kException;
        return throwWasmError(ctx, err);
    }

    if (sig->results.isEmpty())
        return js::kUndefined;
    if (sig->results.size() == 1)
        return wasmToJsValue(ctx, wasmResults[0], sig->results[0]);

    js::Value arr = js::newArray(ctx);
    for (usize i = 0; i < sig->results.size(); ++i)
        js::setElement(ctx, arr, static_cast<uint32_t>(i), wasmToJsValue(ctx, wasmResults[i], sig->results[i]));
    return arr;
}

js::Value createExportedFunction(js::Context* ctx, js::Value instanceObj, u32 funcIndex, const FuncType& sig)
{
    char indexName[16];
    snprintf(indexName, sizeof(indexName), "%u", funcIndex);
    js::Value data[1] = { instanceObj };
    js::Value fn = js::newFunctionData(
        ctx,
        &callExportedWasmFunction,
        indexName,
        static_cast<int>(sig.params.size()),
        static_cast<int>(funcIndex),
        1,
        data);
    if (!js::isException(fn)) {
        js::defineValue(ctx, fn, "__mhWasmInstance", instanceObj, js::kConfigurable);
        js::defineValue(ctx, fn, "__mhWasmFuncIndex", js::newUint32(ctx, funcIndex), js::kConfigurable);
    }
    return fn;
}

js::Value jsModuleConstructor(js::Context* ctx, js::Value newTarget, int argc, js::Value* argv)
{
    if (js::isUndefined(newTarget))
        return js::throwTypeError(ctx, "WebAssembly.Module must be called with new");
    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.Module requires a BufferSource argument");

    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return js::kException;

    Error err;
    Ref<Module> mod = Module::compile(bytes, len, err);
    if (!mod)
        return throwWasmError(ctx, err);

    return wrapModuleObject(ctx, move(mod));
}

js::Value jsModuleExports(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.Module.exports requires a Module");
    auto* handle = static_cast<JsModuleHandle*>(js::opaqueOrThrow(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return js::kException;

    js::Value arr = js::newArray(ctx);
    const auto& exps = handle->module->exports();
    for (usize i = 0; i < exps.size(); ++i) {
        js::Value item = js::newObject(ctx);
        js::setProperty(ctx, item, "name", js::newStringLen(ctx, exps[i].name.data(), exps[i].name.size()));
        js::setProperty(ctx, item, "kind", js::newString(ctx, externalKindString(exps[i].kind)));
        js::setElement(ctx, arr, static_cast<uint32_t>(i), item);
    }
    return arr;
}

js::Value jsModuleImports(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.Module.imports requires a Module");
    auto* handle = static_cast<JsModuleHandle*>(js::opaqueOrThrow(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return js::kException;

    js::Value arr = js::newArray(ctx);
    const auto& imps = handle->module->imports();
    for (usize i = 0; i < imps.size(); ++i) {
        js::Value item = js::newObject(ctx);
        js::setProperty(ctx, item, "module", js::newStringLen(ctx, imps[i].moduleName.data(), imps[i].moduleName.size()));
        js::setProperty(ctx, item, "name", js::newStringLen(ctx, imps[i].fieldName.data(), imps[i].fieldName.size()));
        js::setProperty(ctx, item, "kind", js::newString(ctx, externalKindString(imps[i].kind)));
        js::setElement(ctx, arr, static_cast<uint32_t>(i), item);
    }
    return arr;
}

js::Value jsModuleCustomSections(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    if (argc < 2)
        return js::throwTypeError(ctx, "WebAssembly.Module.customSections requires (module, sectionName)");
    auto* handle = static_cast<JsModuleHandle*>(js::opaqueOrThrow(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return js::kException;

    size_t nameLen = 0;
    const char* nameStr = js::toCStringLen(ctx, &nameLen, argv[1]);
    if (!nameStr)
        return js::kException;

    js::Value arr = js::newArray(ctx);
    uint32_t outIdx = 0;
    const auto& sections = handle->module->customSections();
    const u8* modBytes = handle->module->bytes().data();
    for (usize i = 0; i < sections.size(); ++i) {
        if (sections[i].name.size() == nameLen && memcmp(sections[i].name.data(), nameStr, nameLen) == 0) {
            js::Value ab = js::newArrayBufferCopy(ctx, modBytes + sections[i].payloadOffset, sections[i].payloadLength);
            js::setElement(ctx, arr, outIdx++, ab);
        }
    }
    js::freeCString(ctx, nameStr);
    return arr;
}

bool toPageCount(js::Context* ctx, js::Value input, u32& pages)
{
    double value = 0;
    if (js::isException(input) || js::toFloat64(ctx, &value, input) < 0)
        return false;
    if (!(value >= 0 && value <= 4294967295.0)) {
        js::throwTypeError(ctx, "WebAssembly page count is outside the unsigned 32-bit range");
        return false;
    }
    pages = static_cast<u32>(value);
    return true;
}

js::Value jsMemoryConstructor(js::Context* ctx, js::Value newTarget, int argc, js::Value* argv)
{
    if (js::isUndefined(newTarget))
        return js::throwTypeError(ctx, "WebAssembly.Memory must be called with new");
    if (argc < 1 || !js::isObject(argv[0]))
        return js::throwTypeError(ctx, "WebAssembly.Memory requires a descriptor object");

    js::Value initVal = js::property(ctx, argv[0], "initial");
    if (js::isUndefined(initVal))
        initVal = js::property(ctx, argv[0], "minimum");
    if (js::isUndefined(initVal))
        return js::throwTypeError(ctx, "WebAssembly.Memory descriptor requires 'initial'");

    uint32_t initial = 0;
    if (!toPageCount(ctx, initVal, initial))
        return js::kException;

    Limits lim {};
    lim.initial = initial;

    js::Value maxVal = js::property(ctx, argv[0], "maximum");
    if (!js::isUndefined(maxVal)) {
        uint32_t maximum = 0;
        if (!toPageCount(ctx, maxVal, maximum))
            return js::kException;
        if (maximum < initial)
            return js::throwRangeError(ctx, "WebAssembly.Memory maximum cannot be less than initial");
        lim.hasMax = true;
        lim.maximum = maximum;
    }

    js::Value sharedVal = js::property(ctx, argv[0], "shared");
    if (js::isException(sharedVal))
        return js::kException;
    lim.isShared = js::toBool(ctx, sharedVal) > 0;
    if (lim.isShared && !lim.hasMax)
        return js::throwTypeError(ctx, "Shared WebAssembly.Memory requires a maximum");

    if (lim.initial > 65536 || (lim.hasMax && lim.maximum > 65536))
        return js::throwRangeError(ctx, "WebAssembly memory exceeds its address space");
    Error err;
    Ref<Memory> mem = Memory::create(lim, err);
    if (!mem)
        return js::throwRangeError(ctx, "%s", err.message);

    return wrapMemoryObject(ctx, move(mem));
}

js::Value jsMemoryBufferGetter(js::Context* ctx, js::Value thisVal, int, js::Value*)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsMemoryHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.memoryId));
    if (!handle || !handle->memory)
        return js::kException;

    js::Value cached = js::slot(thisVal, 0);
    if (!js::isUndefined(cached))
        return cached;

    Ref<Memory> retained = Ref<Memory>::retain(handle->memory.get());
    const bool shared = handle->memory->limits().isShared;
    js::Value ab = js::newArrayBuffer(
        ctx,
        handle->memory->data(),
        handle->memory->byteLength(),
        &releaseWasmBuffer,
        retained.get(),
        shared);
    if (js::isException(ab))
        return js::kException;
    (void)retained.leak();

    if (shared) {
        if (js::preventExtensions(ctx, ab) < 0)
            return js::kException;
    } else {
        js::preventArrayBufferTransfer(ctx, ab);
    }
    js::setSlot(thisVal, 0, ab);
    handle->hasBuffer = true;
    return ab;
}

js::Value jsMemoryGrow(js::Context* ctx, js::Value thisVal, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsMemoryHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.memoryId));
    if (!handle || !handle->memory)
        return js::kException;

    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.Memory.grow requires a page count");
    u32 delta = 0;
    if (!toPageCount(ctx, argv[0], delta))
        return js::kException;

    i32 prev = handle->memory->grow(delta);
    if (prev < 0)
        return js::throwRangeError(ctx, "WebAssembly.Memory.grow exceeds maximum pages");

    return js::newInt32(ctx, prev);
}

bool bindValueToTableSlot(js::Context* ctx, JsTableHandle* handle, u32 index, js::Value value)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    if (handle->table->type().elemType == ValType::FuncRef) {
        if (js::isNull(value)) {
            handle->table->setRaw(index, kNullRef);
            js::setElement(ctx, js::slot(handle->object.get(), kTableValues), index, js::kNull);
            return true;
        }
        js::Value instProp = js::isObject(value) ? js::property(ctx, value, "__mhWasmInstance") : js::kUndefined;
        js::Value idxProp = js::isObject(value) ? js::property(ctx, value, "__mhWasmFuncIndex") : js::kUndefined;
        auto* instHandle = js::isObject(instProp)
            ? static_cast<JsInstanceHandle*>(js::opaque(instProp, cls.instanceId))
            : nullptr;
        uint32_t fnIdx = 0;
        bool validExport = instHandle && instHandle->instance && js::toUint32(ctx, &fnIdx, idxProp) == 0;
        if (!validExport) {
            js::throwTypeError(ctx, "WebAssembly.Table of funcref requires null or an exported WebAssembly function");
            return false;
        }
        FuncRefEntry entry {};
        entry.instance = instHandle->instance.get();
        entry.funcIndex = fnIdx;
        entry.isNull = false;
        retainInstanceInTable(ctx, *handle->table, *instHandle->instance);
        handle->table->setFunc(index, entry, fnIdx);
        js::setElement(ctx, js::slot(handle->object.get(), kTableValues), index, value);
        handle->table->setHasCallable(index);
        return true;
    }

    handle->table->setRaw(index, js::isNull(value) ? kNullRef : 1);
    js::setElement(ctx, js::slot(handle->object.get(), kTableValues), index, value);
    return true;
}

js::Value jsTableConstructor(js::Context* ctx, js::Value newTarget, int argc, js::Value* argv)
{
    if (js::isUndefined(newTarget))
        return js::throwTypeError(ctx, "WebAssembly.Table must be called with new");
    if (argc < 1 || !js::isObject(argv[0]))
        return js::throwTypeError(ctx, "WebAssembly.Table requires a descriptor object");

    js::Value elemVal = js::property(ctx, argv[0], "element");
    const char* elemStr = js::toCString(ctx, elemVal);
    ValType elemType = ValType::FuncRef;
    bool validElem = elemStr && (strcmp(elemStr, "anyfunc") == 0 || strcmp(elemStr, "funcref") == 0 || strcmp(elemStr, "externref") == 0);
    if (elemStr && strcmp(elemStr, "externref") == 0)
        elemType = ValType::ExternRef;
    js::freeCString(ctx, elemStr);
    if (!validElem)
        return js::throwTypeError(ctx, "WebAssembly.Table element must be 'funcref', 'anyfunc', or 'externref'");

    js::Value initVal = js::property(ctx, argv[0], "initial");
    if (js::isUndefined(initVal))
        initVal = js::property(ctx, argv[0], "minimum");
    uint32_t initial = 0;
    if (js::isUndefined(initVal) || js::toUint32(ctx, &initial, initVal) < 0)
        return js::throwTypeError(ctx, "WebAssembly.Table requires 'initial'");

    TableType tt {};
    tt.elemType = elemType;
    tt.limits.initial = initial;

    js::Value maxVal = js::property(ctx, argv[0], "maximum");
    if (!js::isUndefined(maxVal)) {
        uint32_t maximum = 0;
        if (js::toUint32(ctx, &maximum, maxVal) < 0)
            return js::kException;
        if (maximum < initial)
            return js::throwRangeError(ctx, "WebAssembly.Table maximum < initial");
        tt.limits.hasMax = true;
        tt.limits.maximum = maximum;
    }

    Error err;
    Ref<Table> tbl = Table::create(tt, err);
    if (!tbl)
        return js::throwRangeError(ctx, "%s", err.message);

    js::Value obj = wrapTableObject(ctx, move(tbl));
    if (js::isException(obj))
        return obj;

    if (argc >= 2 && !js::isUndefined(argv[1])) {
        RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
        auto* handle = static_cast<JsTableHandle*>(js::opaque(obj, cls.tableId));
        for (u32 i = 0; i < initial; ++i) {
            if (!bindValueToTableSlot(ctx, handle, i, argv[1]))
                return js::kException;
        }
    }
    return obj;
}

js::Value jsTableLengthGetter(js::Context* ctx, js::Value thisVal, int, js::Value*)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsTableHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return js::kException;
    return js::newUint32(ctx, handle->table->size());
}

js::Value jsTableGet(js::Context* ctx, js::Value thisVal, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsTableHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return js::kException;

    uint32_t index = 0;
    if (argc < 1 || js::toUint32(ctx, &index, argv[0]) < 0)
        return js::kException;
    if (index >= handle->table->size())
        return js::throwRangeError(ctx, "WebAssembly.Table.get index out of bounds");

    if (handle->table->getRaw(index) == kNullRef)
        return js::kNull;

    if (handle->table->type().elemType != ValType::FuncRef)
        return js::element(ctx, js::slot(handle->object.get(), kTableValues), index);

    const FuncRefEntry entry = *handle->table->getFunc(index);
    if (entry.hasCallable)
        return js::element(ctx, js::slot(handle->object.get(), kTableValues), index);
    const FuncType* sig = entry.instance ? entry.instance->module().funcSignature(entry.funcIndex) : nullptr;
    if (sig) {
        js::Value fn = createExportedFunction(ctx, instanceObject(*entry.instance), entry.funcIndex, *sig);
        if (js::isException(fn))
            return fn;
        js::setElement(ctx, js::slot(handle->object.get(), kTableValues), index, fn);
        handle->table->setHasCallable(index);
        return fn;
    }
    return js::kNull;
}

js::Value jsTableSet(js::Context* ctx, js::Value thisVal, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsTableHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return js::kException;

    uint32_t index = 0;
    if (argc < 1 || js::toUint32(ctx, &index, argv[0]) < 0)
        return js::kException;
    if (index >= handle->table->size())
        return js::throwRangeError(ctx, "WebAssembly.Table.set index out of bounds");

    js::Value val = argc >= 2 ? argv[1] : (handle->table->type().elemType == ValType::FuncRef ? js::kNull : js::kUndefined);
    if (!bindValueToTableSlot(ctx, handle, index, val))
        return js::kException;
    return js::kUndefined;
}

js::Value jsTableGrow(js::Context* ctx, js::Value thisVal, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsTableHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return js::kException;

    uint32_t delta = 0;
    if (argc < 1 || js::toUint32(ctx, &delta, argv[0]) < 0)
        return js::kException;

    i32 prev = handle->table->grow(delta, kNullRef);
    if (prev < 0)
        return js::throwRangeError(ctx, "WebAssembly.Table.grow exceeds maximum size");

    if (argc >= 2 && !js::isUndefined(argv[1])) {
        for (u32 i = static_cast<u32>(prev); i < handle->table->size(); ++i) {
            if (!bindValueToTableSlot(ctx, handle, i, argv[1]))
                return js::kException;
        }
    }
    return js::newInt32(ctx, prev);
}

js::Value jsGlobalConstructor(js::Context* ctx, js::Value newTarget, int argc, js::Value* argv)
{
    if (js::isUndefined(newTarget))
        return js::throwTypeError(ctx, "WebAssembly.Global must be called with new");
    if (argc < 1 || !js::isObject(argv[0]))
        return js::throwTypeError(ctx, "WebAssembly.Global requires a descriptor object");

    js::Value valProp = js::property(ctx, argv[0], "value");
    const char* valStr = js::toCString(ctx, valProp);
    ValType vt = ValType::I32;
    bool okType = parseValTypeName(valStr, vt);
    js::freeCString(ctx, valStr);
    if (!okType)
        return js::throwTypeError(ctx, "Unsupported WebAssembly.Global value type");

    js::Value mutProp = js::property(ctx, argv[0], "mutable");
    bool isMut = js::toBool(ctx, mutProp) > 0;

    Value initVal = Value::zero(vt);
    if (argc >= 2 && !js::isUndefined(argv[1])) {
        if (!jsToWasmValue(ctx, argv[1], vt, initVal))
            return js::kException;
    }

    GlobalType gt { vt, isMut };
    Ref<Global> glb = Global::create(gt, initVal);
    js::Value obj = wrapGlobalObject(ctx, move(glb));
    if (!js::isException(obj) && (vt == ValType::ExternRef || vt == ValType::FuncRef))
        js::setSlot(obj, 0, argc >= 2 ? argv[1] : js::kNull);
    return obj;
}

js::Value jsGlobalValueGetter(js::Context* ctx, js::Value thisVal, int, js::Value*)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsGlobalHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.globalId));
    if (!handle || !handle->global)
        return js::kException;

    ValType vt = handle->global->type().type;
    if ((vt == ValType::ExternRef || vt == ValType::FuncRef) && !js::isUndefined(js::slot(thisVal, 0)))
        return js::slot(thisVal, 0);
    return wasmToJsValue(ctx, handle->global->get(), vt);
}

js::Value jsGlobalValueSetter(js::Context* ctx, js::Value thisVal, int argc, js::Value* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsGlobalHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.globalId));
    if (!handle || !handle->global)
        return js::kException;

    if (!handle->global->type().isMutable)
        return js::throwTypeError(ctx, "Cannot mutate an immutable WebAssembly.Global");
    if (argc < 1)
        return js::throwTypeError(ctx, "Missing value for WebAssembly.Global setter");

    ValType vt = handle->global->type().type;
    Value v {};
    if (!jsToWasmValue(ctx, argv[0], vt, v))
        return js::kException;
    handle->global->set(v);
    if (vt == ValType::ExternRef || vt == ValType::FuncRef)
        js::setSlot(thisVal, 0, argv[0]);
    return js::kUndefined;
}

js::Value instantiateFromModule(js::Context* ctx, Ref<Module> mod, js::Value importObj)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));

    if (!mod->imports().isEmpty() && (js::isUndefined(importObj) || !js::isObject(importObj)))
        return js::throwTypeError(ctx, "WebAssembly.Instance requires an importObject for modules with imports");

    js::Value instObj = js::newObjectClass(ctx, cls.instanceId);
    if (js::isException(instObj))
        return instObj;

    auto* instHandle = constructAt<JsInstanceHandle>(memory::allocate(Pool::Script, sizeof(JsInstanceHandle)));
    instHandle->runtime = js::runtimeOf(ctx);
    instHandle->object.set(instObj);
    js::setOpaque(instObj, instHandle);
    js::Value importedFunctions = newInternalList(ctx);
    js::Value memoryObjects = newInternalList(ctx);
    js::Value tableObjects = newInternalList(ctx);
    js::setSlot(instObj, kInstanceFunctions, importedFunctions);
    js::setSlot(instObj, kInstanceMemories, memoryObjects);
    js::setSlot(instObj, kInstanceTables, tableObjects);

    ImportedObjects importedObjects;

    const auto& imps = mod->imports();
    for (usize i = 0; i < imps.size(); ++i) {
        const ImportDesc& imp = imps[i];
        js::Key modAtom = js::newKeyLen(ctx, imp.moduleName.data(), imp.moduleName.size());
        js::Value modNs = js::property(ctx, importObj, modAtom);
        if (js::isException(modNs))
            return js::kException;
        if (!js::isObject(modNs))
            return js::throwTypeError(ctx, "Import module namespace must be an object");

        js::Key fieldAtom = js::newKeyLen(ctx, imp.fieldName.data(), imp.fieldName.size());
        js::Value val = js::property(ctx, modNs, fieldAtom);
        if (js::isException(val))
            return js::kException;

        Error linkErr;
        switch (imp.kind) {
        case ExternalKind::Function: {
            if (!js::isFunction(ctx, val)) {
                linkErr.set(ErrorKind::Link, "Imported function is not callable");
                return throwWasmError(ctx, linkErr);
            }
            js::setElement(ctx, importedFunctions, instHandle->functionCount++, val);
            break;
        }
        case ExternalKind::Memory: {
            auto* memH = static_cast<JsMemoryHandle*>(js::opaque(val, cls.memoryId));
            if (!memH || !memH->memory) {
                linkErr.set(ErrorKind::Link, "Imported memory is not a WebAssembly.Memory");
                return throwWasmError(ctx, linkErr);
            }
            importedObjects.memories.push(memH->memory);
            js::setElement(ctx, memoryObjects, instHandle->memoryCount++, val);
            break;
        }
        case ExternalKind::Table: {
            auto* tblH = static_cast<JsTableHandle*>(js::opaque(val, cls.tableId));
            if (!tblH || !tblH->table) {
                linkErr.set(ErrorKind::Link, "Imported table is not a WebAssembly.Table");
                return throwWasmError(ctx, linkErr);
            }
            importedObjects.tables.push(tblH->table);
            js::setElement(ctx, tableObjects, instHandle->tableCount++, val);
            break;
        }
        case ExternalKind::Global: {
            auto* glbH = js::isObject(val) ? static_cast<JsGlobalHandle*>(js::opaque(val, cls.globalId)) : nullptr;
            if (glbH && glbH->global) {
                importedObjects.globals.push(glbH->global);
            } else if (!imp.globalType.isMutable && imp.globalType.type != ValType::V128) {
                Value gv {};
                if (!jsToWasmValue(ctx, val, imp.globalType.type, gv))
                    return js::kException;
                importedObjects.globals.push(Global::create(imp.globalType, gv));
            } else {
                linkErr.set(ErrorKind::Link, imp.globalType.type == ValType::V128 ? "v128 global import must be a WebAssembly.Global object" : "Mutable global import must be a WebAssembly.Global object");
                return throwWasmError(ctx, linkErr);
            }
            break;
        }
        }
    }

    Error err;
    const HostInterface host { instHandle, &callJsImportedFunction, &retainInTable, &shouldContinue };
    instHandle->instance = Instance::create(mod, host, importedObjects, err);
    if (!instHandle->instance)
        return throwWasmError(ctx, err);
    while (Table* table = instHandle->instance->table(instHandle->tableCount)) {
        js::Value tableObject = wrapTableObject(ctx, Ref<Table>::retain(table));
        if (js::isException(tableObject))
            return tableObject;
        js::setElement(ctx, tableObjects, instHandle->tableCount++, tableObject);
    }

    Activation activation { ctx };
    if (!instHandle->instance->initialize(&activation, err)) {
        if (activation.threwException && js::hasException(ctx))
            return js::kException;
        return throwWasmError(ctx, err);
    }

    js::Value exportsObj = js::newObjectProto(ctx, js::kNull);
    const auto& exps = mod->exports();
    for (usize i = 0; i < exps.size(); ++i) {
        const ExportDesc& exp = exps[i];
        js::Value expVal = js::kUndefined;
        switch (exp.kind) {
        case ExternalKind::Function: {
            const FuncType* sig = mod->funcSignature(exp.index);
            if (sig)
                expVal = createExportedFunction(ctx, instObj, exp.index, *sig);
            break;
        }
        case ExternalKind::Memory: {
            Memory* mem = instHandle->instance->memory(exp.index);
            if (!mem)
                break;
            expVal = js::element(ctx, memoryObjects, exp.index);
            if (js::isUndefined(expVal)) {
                expVal = wrapMemoryObject(ctx, Ref<Memory>::retain(mem));
                if (js::isException(expVal))
                    return expVal;
                js::setElement(ctx, memoryObjects, exp.index, expVal);
            }
            break;
        }
        case ExternalKind::Table: {
            expVal = js::element(ctx, tableObjects, exp.index);
            break;
        }
        case ExternalKind::Global: {
            Global* glb = instHandle->instance->global(exp.index);
            if (glb)
                expVal = wrapGlobalObject(ctx, Ref<Global>::retain(glb));
            break;
        }
        }
        js::Key nameAtom = js::newKeyLen(ctx, exp.name.data(), exp.name.size());
        js::defineValue(ctx, exportsObj, nameAtom, expVal, js::kEnumerable);
    }
    js::freezeObject(ctx, exportsObj);
    js::setSlot(instObj, kInstanceExports, exportsObj);

    return instObj;
}

js::Value jsInstanceConstructor(js::Context* ctx, js::Value newTarget, int argc, js::Value* argv)
{
    if (js::isUndefined(newTarget))
        return js::throwTypeError(ctx, "WebAssembly.Instance must be called with new");
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.Instance requires a WebAssembly.Module");
    auto* modH = static_cast<JsModuleHandle*>(js::opaqueOrThrow(ctx, argv[0], cls.moduleId));
    if (!modH || !modH->module)
        return js::kException;

    js::Value importObj = argc >= 2 ? argv[1] : js::kUndefined;
    return instantiateFromModule(ctx, modH->module, importObj);
}

js::Value jsInstanceExportsGetter(js::Context* ctx, js::Value thisVal, int, js::Value*)
{
    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    auto* handle = static_cast<JsInstanceHandle*>(js::opaqueOrThrow(ctx, thisVal, cls.instanceId));
    if (!handle)
        return js::kException;
    return js::slot(thisVal, kInstanceExports);
}

js::Value jsWasmValidate(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    if (argc < 1)
        return js::throwTypeError(ctx, "WebAssembly.validate requires a BufferSource");
    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return js::kException;
    return js::newBool(ctx, Module::validate(bytes, len));
}

js::Value rejectCurrentExceptionAsPromise(js::Context* ctx)
{
    js::Value exc = js::takeException(ctx);
    js::Value p = js::newSettledPromise(ctx, true, exc);
    return p;
}

js::Value jsWasmCompile(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    if (argc < 1) {
        js::throwTypeError(ctx, "WebAssembly.compile requires a BufferSource");
        return rejectCurrentExceptionAsPromise(ctx);
    }
    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return rejectCurrentExceptionAsPromise(ctx);

    Error err;
    Ref<Module> mod = Module::compile(bytes, len, err);
    if (!mod) {
        throwWasmError(ctx, err);
        return rejectCurrentExceptionAsPromise(ctx);
    }

    js::Value modObj = wrapModuleObject(ctx, move(mod));
    if (js::isException(modObj))
        return rejectCurrentExceptionAsPromise(ctx);

    js::Value p = js::newSettledPromise(ctx, false, modObj);
    return p;
}

js::Value jsWasmInstantiate(js::Context* ctx, js::Value, int argc, js::Value* argv)
{
    if (argc < 1) {
        js::throwTypeError(ctx, "WebAssembly.instantiate requires a Module or BufferSource");
        return rejectCurrentExceptionAsPromise(ctx);
    }

    RuntimeClasses cls = getOrRegisterClasses(js::runtimeOf(ctx));
    js::Value importObj = argc >= 2 ? argv[1] : js::kUndefined;

    auto* modH = js::isObject(argv[0]) ? static_cast<JsModuleHandle*>(js::opaque(argv[0], cls.moduleId)) : nullptr;
    if (modH && modH->module) {
        js::Value instObj = instantiateFromModule(ctx, modH->module, importObj);
        if (js::isException(instObj))
            return rejectCurrentExceptionAsPromise(ctx);
        js::Value p = js::newSettledPromise(ctx, false, instObj);
        return p;
    }

    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return rejectCurrentExceptionAsPromise(ctx);

    Error err;
    Ref<Module> mod = Module::compile(bytes, len, err);
    if (!mod) {
        throwWasmError(ctx, err);
        return rejectCurrentExceptionAsPromise(ctx);
    }

    js::Value modObj = wrapModuleObject(ctx, mod);
    if (js::isException(modObj))
        return rejectCurrentExceptionAsPromise(ctx);

    js::Value instObj = instantiateFromModule(ctx, move(mod), importObj);
    if (js::isException(instObj))
        return rejectCurrentExceptionAsPromise(ctx);

    js::Value pair = js::newObject(ctx);
    js::setProperty(ctx, pair, "module", modObj);
    js::setProperty(ctx, pair, "instance", instObj);
    js::Value p = js::newSettledPromise(ctx, false, pair);
    return p;
}

void defineGetterSetter(js::Context* ctx, js::Value proto, const char* name, js::NativeFunction getter, js::NativeFunction setter)
{
    js::Key atom = js::newKey(ctx, name);
    js::Value getFn = getter ? js::newFunction(ctx, getter, name, 0) : js::kUndefined;
    js::Value setFn = setter ? js::newFunction(ctx, setter, name, 1) : js::kUndefined;
    js::defineAccessor(ctx, proto, atom, getFn, setFn, js::kConfigurable | js::kEnumerable);
}

void setToStringTag(js::Context* ctx, js::Value obj, const char* tag)
{
    js::defineValue(ctx, obj, js::valueToKey(ctx, js::newSymbol(ctx, "Symbol.toStringTag")), js::newString(ctx, tag), js::kConfigurable);
}

const char kWasmStreamingGlue[] =
#include "wasm/wasm_prelude.inc"
    ;

}

void registerRuntimeClasses(js::Runtime* runtime)
{
    if (runtime)
        getOrRegisterClasses(runtime);
}

void unregisterRuntimeClasses(js::Runtime* runtime)
{
    if (!runtime)
        return;
    pthread_mutex_lock(&g_classesMutex);
    for (usize i = 0; i < kMaxTrackedRuntimes; ++i) {
        if (g_runtimeClasses[i].runtime == runtime) {
            g_runtimeClasses[i] = RuntimeClasses {};
            break;
        }
    }
    pthread_mutex_unlock(&g_classesMutex);
}

bool installWebAssembly(js::Context* context)
{
    if (!context)
        return false;
    js::Runtime* rt = js::runtimeOf(context);
    RuntimeClasses cls = getOrRegisterClasses(rt);

    js::Value wasmNs = js::newObject(context);
    setToStringTag(context, wasmNs, "WebAssembly");

    js::Value modProto = js::newObject(context);
    setToStringTag(context, modProto, "WebAssembly.Module");
    js::Value modCtor = js::newConstructor(context, &jsModuleConstructor, "Module", 1);
    js::setConstructorPrototype(context, modCtor, modProto);
    js::setClassPrototype(context, cls.moduleId, modProto);
    js::setProperty(context, modCtor, "exports", js::newFunction(context, &jsModuleExports, "exports", 1));
    js::setProperty(context, modCtor, "imports", js::newFunction(context, &jsModuleImports, "imports", 1));
    js::setProperty(context, modCtor, "customSections", js::newFunction(context, &jsModuleCustomSections, "customSections", 2));
    js::defineValue(context, wasmNs, "Module", modCtor, js::kWritable | js::kConfigurable);

    js::Value instProto = js::newObject(context);
    setToStringTag(context, instProto, "WebAssembly.Instance");
    defineGetterSetter(context, instProto, "exports", &jsInstanceExportsGetter, nullptr);
    js::Value instCtor = js::newConstructor(context, &jsInstanceConstructor, "Instance", 1);
    js::setConstructorPrototype(context, instCtor, instProto);
    js::setClassPrototype(context, cls.instanceId, instProto);
    js::defineValue(context, wasmNs, "Instance", instCtor, js::kWritable | js::kConfigurable);

    js::Value memProto = js::newObject(context);
    setToStringTag(context, memProto, "WebAssembly.Memory");
    defineGetterSetter(context, memProto, "buffer", &jsMemoryBufferGetter, nullptr);
    js::setProperty(context, memProto, "grow", js::newFunction(context, &jsMemoryGrow, "grow", 1));
    js::Value memCtor = js::newConstructor(context, &jsMemoryConstructor, "Memory", 1);
    js::setConstructorPrototype(context, memCtor, memProto);
    js::setClassPrototype(context, cls.memoryId, memProto);
    js::defineValue(context, wasmNs, "Memory", memCtor, js::kWritable | js::kConfigurable);

    js::Value tblProto = js::newObject(context);
    setToStringTag(context, tblProto, "WebAssembly.Table");
    defineGetterSetter(context, tblProto, "length", &jsTableLengthGetter, nullptr);
    js::setProperty(context, tblProto, "get", js::newFunction(context, &jsTableGet, "get", 1));
    js::setProperty(context, tblProto, "set", js::newFunction(context, &jsTableSet, "set", 1));
    js::setProperty(context, tblProto, "grow", js::newFunction(context, &jsTableGrow, "grow", 1));
    js::Value tblCtor = js::newConstructor(context, &jsTableConstructor, "Table", 1);
    js::setConstructorPrototype(context, tblCtor, tblProto);
    js::setClassPrototype(context, cls.tableId, tblProto);
    js::defineValue(context, wasmNs, "Table", tblCtor, js::kWritable | js::kConfigurable);

    js::Value glbProto = js::newObject(context);
    setToStringTag(context, glbProto, "WebAssembly.Global");
    defineGetterSetter(context, glbProto, "value", &jsGlobalValueGetter, &jsGlobalValueSetter);
    js::setProperty(context, glbProto, "valueOf", js::newFunction(context, &jsGlobalValueGetter, "valueOf", 0));
    js::Value glbCtor = js::newConstructor(context, &jsGlobalConstructor, "Global", 1);
    js::setConstructorPrototype(context, glbCtor, glbProto);
    js::setClassPrototype(context, cls.globalId, glbProto);
    js::defineValue(context, wasmNs, "Global", glbCtor, js::kWritable | js::kConfigurable);

    js::defineValue(context, wasmNs, "validate", js::newFunction(context, &jsWasmValidate, "validate", 1), js::kWritable | js::kConfigurable | js::kEnumerable);
    js::defineValue(context, wasmNs, "compile", js::newFunction(context, &jsWasmCompile, "compile", 1), js::kWritable | js::kConfigurable | js::kEnumerable);
    js::defineValue(context, wasmNs, "instantiate", js::newFunction(context, &jsWasmInstantiate, "instantiate", 1), js::kWritable | js::kConfigurable | js::kEnumerable);

    js::Value global = js::globalObject(context);
    js::defineValue(context, global, "WebAssembly", wasmNs, js::kWritable | js::kConfigurable);

    js::Value glueRes = js::evaluate(context, kWasmStreamingGlue, sizeof(kWasmStreamingGlue) - 1, "<wasm-init>", true);
    if (js::isException(glueRes)) {
        js::takeException(context);
        return false;
    }
    return true;
}

}
