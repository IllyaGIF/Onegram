#include "wasm/wasm_js.h"
#include "wasm/wasm_vm.h"

#include <pthread.h>
#include <quickjs.h>
#include <stdio.h>
#include <string.h>

namespace mh::wasm {

namespace {

struct RuntimeClasses {
    JSRuntime* runtime { nullptr };
    JSClassID moduleId { 0 };
    JSClassID instanceId { 0 };
    JSClassID memoryId { 0 };
    JSClassID tableId { 0 };
    JSClassID globalId { 0 };
};

constexpr usize kMaxTrackedRuntimes = 32;
pthread_mutex_t g_classesMutex = PTHREAD_MUTEX_INITIALIZER;
RuntimeClasses g_runtimeClasses[kMaxTrackedRuntimes] {};

struct JsModuleHandle {
    Ref<Module> module;
};

struct JsMemoryHandle : MemoryGrowthObserver {
    Ref<Memory> memory;
    JSRuntime* runtime { nullptr };
    JSValue cachedBuffer { JS_UNDEFINED };
};

struct JsTableHandle {
    Ref<Table> table;
    JSRuntime* runtime { nullptr };
    JSValue jsEntries { JS_UNDEFINED };
};

struct JsGlobalHandle {
    Ref<Global> global;
    JSRuntime* runtime { nullptr };
    JSValue jsRefValue { JS_UNDEFINED };
};

struct JsInstanceHandle {
    Ref<Instance> instance;
    JSRuntime* runtime { nullptr };
    JSContext* activeContext { nullptr };
    JSValue exportsObj { JS_UNDEFINED };
    Vector<JSValue, Pool::Script> importedFuncs;
    Vector<JSValue, Pool::Script> memoryObjects;
    bool hadJsException { false };
};

void* wasmBufferRealloc(JSRuntime*, void* opaque, void*, size_t size)
{
    if (size == 0 && opaque) {
        auto adopted = Ref<Memory>::adopt(static_cast<Memory*>(opaque));
    }
    return nullptr;
}

void finalizeModule(JSRuntime*, JSValue val)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsModuleHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle) {
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(JsModuleHandle));
    }
}

void invalidateMemoryBuffer(MemoryGrowthObserver& observer)
{
    auto& handle = static_cast<JsMemoryHandle&>(observer);
    if (JS_IsUndefined(handle.cachedBuffer))
        return;
    JS_DetachArrayBufferRT(handle.runtime, handle.cachedBuffer);
    JS_FreeValueRT(handle.runtime, handle.cachedBuffer);
    handle.cachedBuffer = JS_UNDEFINED;
}

void finalizeMemory(JSRuntime* rt, JSValue val)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsMemoryHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle) {
        handle->memory->removeGrowthObserver(*handle);
        if (!JS_IsUndefined(handle->cachedBuffer)) {
            handle->memory->retainUnobservedViews();
            JS_FreeValueRT(rt, handle->cachedBuffer);
        }
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(JsMemoryHandle));
    }
}

void finalizeTable(JSRuntime* rt, JSValue val)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsTableHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle) {
        if (!JS_IsUndefined(handle->jsEntries))
            JS_FreeValueRT(rt, handle->jsEntries);
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(JsTableHandle));
    }
}

void finalizeGlobal(JSRuntime* rt, JSValue val)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsGlobalHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle) {
        if (!JS_IsUndefined(handle->jsRefValue))
            JS_FreeValueRT(rt, handle->jsRefValue);
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(JsGlobalHandle));
    }
}

void finalizeInstance(JSRuntime* rt, JSValue val)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsInstanceHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle) {
        if (!JS_IsUndefined(handle->exportsObj))
            JS_FreeValueRT(rt, handle->exportsObj);
        for (JSValue value : handle->importedFuncs)
            JS_FreeValueRT(rt, value);
        for (JSValue value : handle->memoryObjects)
            JS_FreeValueRT(rt, value);
        destroyAt(handle);
        memory::deallocate(Pool::Script, handle, sizeof(JsInstanceHandle));
    }
}

void markMemory(JSRuntime* rt, JSValueConst val, JS_MarkFunc* markFunc)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsMemoryHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle && !JS_IsUndefined(handle->cachedBuffer))
        JS_MarkValue(rt, handle->cachedBuffer, markFunc);
}

void markTable(JSRuntime* rt, JSValueConst val, JS_MarkFunc* markFunc)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsTableHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle && !JS_IsUndefined(handle->jsEntries))
        JS_MarkValue(rt, handle->jsEntries, markFunc);
}

void markGlobal(JSRuntime* rt, JSValueConst val, JS_MarkFunc* markFunc)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsGlobalHandle*>(JS_GetAnyOpaque(val, &cid));
    if (handle && !JS_IsUndefined(handle->jsRefValue))
        JS_MarkValue(rt, handle->jsRefValue, markFunc);
}

void markInstance(JSRuntime* rt, JSValueConst val, JS_MarkFunc* markFunc)
{
    JSClassID cid = 0;
    auto* handle = static_cast<JsInstanceHandle*>(JS_GetAnyOpaque(val, &cid));
    if (!handle)
        return;
    if (!JS_IsUndefined(handle->exportsObj))
        JS_MarkValue(rt, handle->exportsObj, markFunc);
    for (JSValue value : handle->importedFuncs)
        JS_MarkValue(rt, value, markFunc);
    for (JSValue value : handle->memoryObjects)
        JS_MarkValue(rt, value, markFunc);
}

RuntimeClasses getOrRegisterClasses(JSRuntime* runtime)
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
    JS_NewClassID(runtime, &entry.moduleId);
    JS_NewClassID(runtime, &entry.instanceId);
    JS_NewClassID(runtime, &entry.memoryId);
    JS_NewClassID(runtime, &entry.tableId);
    JS_NewClassID(runtime, &entry.globalId);

    const JSClassDef modDef { "WebAssembly.Module", &finalizeModule, nullptr, nullptr, nullptr };
    const JSClassDef instDef { "WebAssembly.Instance", &finalizeInstance, &markInstance, nullptr, nullptr };
    const JSClassDef memDef { "WebAssembly.Memory", &finalizeMemory, &markMemory, nullptr, nullptr };
    const JSClassDef tblDef { "WebAssembly.Table", &finalizeTable, &markTable, nullptr, nullptr };
    const JSClassDef glbDef { "WebAssembly.Global", &finalizeGlobal, &markGlobal, nullptr, nullptr };

    JS_NewClass(runtime, entry.moduleId, &modDef);
    JS_NewClass(runtime, entry.instanceId, &instDef);
    JS_NewClass(runtime, entry.memoryId, &memDef);
    JS_NewClass(runtime, entry.tableId, &tblDef);
    JS_NewClass(runtime, entry.globalId, &glbDef);

    if (freeSlot < kMaxTrackedRuntimes)
        g_runtimeClasses[freeSlot] = entry;

    pthread_mutex_unlock(&g_classesMutex);
    return entry;
}

JSValue throwWasmError(JSContext* ctx, const Error& err)
{
    const char* ctorName = "RuntimeError";
    if (err.kind == ErrorKind::Compile)
        ctorName = "CompileError";
    else if (err.kind == ErrorKind::Link)
        ctorName = "LinkError";

    JSValue global = JS_GetGlobalObject(ctx);
    JSValue wasmNs = JS_GetPropertyStr(ctx, global, "WebAssembly");
    JS_FreeValue(ctx, global);
    if (JS_IsObject(wasmNs)) {
        JSValue ctor = JS_GetPropertyStr(ctx, wasmNs, ctorName);
        JS_FreeValue(ctx, wasmNs);
        if (JS_IsConstructor(ctx, ctor)) {
            JSValue msg = JS_NewString(ctx, err.message[0] ? err.message : "WebAssembly error");
            JSValue errObj = JS_CallConstructor(ctx, ctor, 1, &msg);
            JS_FreeValue(ctx, msg);
            JS_FreeValue(ctx, ctor);
            if (!JS_IsException(errObj))
                return JS_Throw(ctx, errObj);
            return JS_EXCEPTION;
        }
        JS_FreeValue(ctx, ctor);
    } else {
        JS_FreeValue(ctx, wasmNs);
    }
    return JS_ThrowPlainError(ctx, "%s", err.message[0] ? err.message : "WebAssembly error");
}

bool extractBufferSource(JSContext* ctx, JSValueConst source, const u8*& bytes, usize& length)
{
    bytes = JS_GetBufferSource(ctx, &length, source, false);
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

bool jsToWasmValue(JSContext* ctx, JSValueConst jsVal, ValType type, Value& out)
{
    switch (type) {
    case ValType::I32: {
        int32_t v = 0;
        if (JS_ToInt32(ctx, &v, jsVal) < 0)
            return false;
        out = Value::makeI32(static_cast<u32>(v));
        return true;
    }
    case ValType::I64: {
        int64_t v = 0;
        if (JS_ToBigInt64(ctx, &v, jsVal) < 0)
            return false;
        out = Value::makeI64(static_cast<u64>(v));
        return true;
    }
    case ValType::F32: {
        double d = 0;
        if (JS_ToFloat64(ctx, &d, jsVal) < 0)
            return false;
        out = Value::makeF32(static_cast<float>(d));
        return true;
    }
    case ValType::F64: {
        double d = 0;
        if (JS_ToFloat64(ctx, &d, jsVal) < 0)
            return false;
        out = Value::makeF64(d);
        return true;
    }
    case ValType::FuncRef:
    case ValType::ExternRef: {
        if (JS_IsNull(jsVal) || JS_IsUndefined(jsVal))
            out = Value::makeRef(kNullRef);
        else
            out = Value::makeRef(1);
        return true;
    }
    case ValType::V128:
        JS_ThrowTypeError(ctx, "v128 values cannot cross JS boundary");
        return false;
    default:
        out = Value::makeI32(0);
        return true;
    }
}

JSValue wasmToJsValue(JSContext* ctx, const Value& val, ValType type)
{
    switch (type) {
    case ValType::I32:
        return JS_NewInt32(ctx, static_cast<int32_t>(val.i32_));
    case ValType::I64:
        return JS_NewBigInt64(ctx, static_cast<int64_t>(val.i64_));
    case ValType::F32:
        return JS_NewFloat64(ctx, static_cast<double>(val.f32_));
    case ValType::F64:
        return JS_NewFloat64(ctx, val.f64_);
    case ValType::FuncRef:
    case ValType::ExternRef:
        return val.ref_ == kNullRef ? JS_NULL : JS_UNDEFINED;
    case ValType::V128:
        return JS_ThrowTypeError(ctx, "v128 values cannot cross JS boundary");
    default:
        return JS_UNDEFINED;
    }
}

JSValue wrapModuleObject(JSContext* ctx, Ref<Module> mod)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    JSValue obj = JS_NewObjectClass(ctx, cls.moduleId);
    if (JS_IsException(obj))
        return obj;
    auto* handle = constructAt<JsModuleHandle>(memory::allocate(Pool::Script, sizeof(JsModuleHandle)));
    handle->module = move(mod);
    JS_SetOpaque(obj, handle);
    return obj;
}

JSValue wrapMemoryObject(JSContext* ctx, Ref<Memory> mem)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    JSValue obj = JS_NewObjectClass(ctx, cls.memoryId);
    if (JS_IsException(obj))
        return obj;
    auto* handle = constructAt<JsMemoryHandle>(memory::allocate(Pool::Script, sizeof(JsMemoryHandle)));
    handle->memory = move(mem);
    handle->runtime = JS_GetRuntime(ctx);
    handle->didGrow = &invalidateMemoryBuffer;
    handle->memory->addGrowthObserver(*handle);
    JS_SetOpaque(obj, handle);
    return obj;
}

JSValue wrapTableObject(JSContext* ctx, Ref<Table> tbl)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    JSValue obj = JS_NewObjectClass(ctx, cls.tableId);
    if (JS_IsException(obj))
        return obj;
    auto* handle = constructAt<JsTableHandle>(memory::allocate(Pool::Script, sizeof(JsTableHandle)));
    handle->table = move(tbl);
    handle->runtime = JS_GetRuntime(ctx);
    handle->jsEntries = JS_NewArray(ctx);
    JS_SetOpaque(obj, handle);
    return obj;
}

JSValue wrapGlobalObject(JSContext* ctx, Ref<Global> glb)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    JSValue obj = JS_NewObjectClass(ctx, cls.globalId);
    if (JS_IsException(obj))
        return obj;
    auto* handle = constructAt<JsGlobalHandle>(memory::allocate(Pool::Script, sizeof(JsGlobalHandle)));
    handle->global = move(glb);
    handle->runtime = JS_GetRuntime(ctx);
    JS_SetOpaque(obj, handle);
    return obj;
}

bool callJsImportedFunction(void* hostContext, u32 importIndex, const FuncType& sig, const Value* args, Value* results, Error& error)
{
    auto* handle = static_cast<JsInstanceHandle*>(hostContext);
    if (!handle || !handle->activeContext || importIndex >= handle->importedFuncs.size()) {
        error.set(ErrorKind::Runtime, "Invalid host function import binding");
        return false;
    }
    JSContext* ctx = handle->activeContext;
    JSValueConst fn = handle->importedFuncs[importIndex];

    for (usize i = 0; i < sig.params.size() + sig.results.size(); ++i) {
        ValType type = i < sig.params.size() ? sig.params[i] : sig.results[i - sig.params.size()];
        if (type == ValType::V128) {
            JS_ThrowTypeError(ctx, "v128 values cannot cross JS boundary");
            handle->hadJsException = true;
            error.set(ErrorKind::Runtime, "Imported JavaScript function uses v128");
            return false;
        }
    }

    Vector<JSValue, Pool::Script> jsArgs;
    jsArgs.reserve(sig.params.size());
    for (usize i = 0; i < sig.params.size(); ++i)
        jsArgs.push(wasmToJsValue(ctx, args[i], sig.params[i]));

    JSValue ret = JS_Call(ctx, fn, JS_UNDEFINED, static_cast<int>(jsArgs.size()), jsArgs.data());
    for (usize i = 0; i < jsArgs.size(); ++i)
        JS_FreeValue(ctx, jsArgs[i]);

    if (JS_IsException(ret)) {
        handle->hadJsException = true;
        error.set(ErrorKind::Runtime, "Imported JavaScript function threw an exception");
        return false;
    }

    if (sig.results.size() == 1) {
        if (!jsToWasmValue(ctx, ret, sig.results[0], results[0])) {
            JS_FreeValue(ctx, ret);
            handle->hadJsException = true;
            error.set(ErrorKind::Runtime, "Failed converting JS return value to WebAssembly result");
            return false;
        }
    } else if (sig.results.size() > 1) {
        for (usize i = 0; i < sig.results.size(); ++i) {
            JSValue elem = JS_GetPropertyUint32(ctx, ret, static_cast<uint32_t>(i));
            bool ok = !JS_IsException(elem) && jsToWasmValue(ctx, elem, sig.results[i], results[i]);
            JS_FreeValue(ctx, elem);
            if (!ok) {
                JS_FreeValue(ctx, ret);
                handle->hadJsException = true;
                error.set(ErrorKind::Runtime, "Failed converting multi-value JS return to WebAssembly");
                return false;
            }
        }
    }

    JS_FreeValue(ctx, ret);
    return true;
}

JSValue callExportedWasmFunction(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv, int magic, JSValueConst* funcData)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* instHandle = static_cast<JsInstanceHandle*>(JS_GetOpaque2(ctx, funcData[0], cls.instanceId));
    if (!instHandle || !instHandle->instance)
        return JS_EXCEPTION;

    u32 funcIndex = static_cast<u32>(magic);
    const FuncType* sig = instHandle->instance->module().funcSignature(funcIndex);
    if (!sig)
        return JS_ThrowTypeError(ctx, "Invalid WebAssembly function index");

    for (usize i = 0; i < sig->params.size(); ++i) {
        if (sig->params[i] == ValType::V128)
            return JS_ThrowTypeError(ctx, "v128 parameters cannot cross JS boundary");
    }
    for (usize i = 0; i < sig->results.size(); ++i) {
        if (sig->results[i] == ValType::V128)
            return JS_ThrowTypeError(ctx, "v128 results cannot cross JS boundary");
    }

    Vector<Value, Pool::Script> wasmArgs;
    wasmArgs.resize(sig->params.size());
    for (usize i = 0; i < sig->params.size(); ++i) {
        JSValueConst arg = (static_cast<int>(i) < argc) ? argv[i] : JS_UNDEFINED;
        if (!jsToWasmValue(ctx, arg, sig->params[i], wasmArgs[i]))
            return JS_EXCEPTION;
    }

    Vector<Value, Pool::Script> wasmResults;
    wasmResults.resize(sig->results.size());

    JSContext* prevCtx = instHandle->activeContext;
    bool prevHadExc = instHandle->hadJsException;
    instHandle->activeContext = ctx;
    instHandle->hadJsException = false;

    Error err;
    bool ok = instHandle->instance->invoke(
        funcIndex,
        wasmArgs.data(),
        static_cast<u32>(wasmArgs.size()),
        wasmResults.data(),
        static_cast<u32>(wasmResults.size()),
        err);

    bool threwJs = instHandle->hadJsException;
    instHandle->activeContext = prevCtx;
    instHandle->hadJsException = prevHadExc;

    if (!ok) {
        if (threwJs && JS_HasException(ctx))
            return JS_EXCEPTION;
        return throwWasmError(ctx, err);
    }

    if (sig->results.isEmpty())
        return JS_UNDEFINED;
    if (sig->results.size() == 1)
        return wasmToJsValue(ctx, wasmResults[0], sig->results[0]);

    JSValue arr = JS_NewArray(ctx);
    for (usize i = 0; i < sig->results.size(); ++i)
        JS_SetPropertyUint32(ctx, arr, static_cast<uint32_t>(i), wasmToJsValue(ctx, wasmResults[i], sig->results[i]));
    return arr;
}

JSValue createExportedFunction(JSContext* ctx, JSValueConst instanceObj, u32 funcIndex, const FuncType& sig)
{
    char indexName[16];
    snprintf(indexName, sizeof(indexName), "%u", funcIndex);
    JSValue data[1] = { instanceObj };
    JSValue fn = JS_NewCFunctionData2(
        ctx,
        &callExportedWasmFunction,
        indexName,
        static_cast<int>(sig.params.size()),
        static_cast<int>(funcIndex),
        1,
        data);
    if (!JS_IsException(fn)) {
        JS_DefinePropertyValueStr(ctx, fn, "__mhWasmInstance", JS_DupValue(ctx, instanceObj), JS_PROP_CONFIGURABLE);
        JS_DefinePropertyValueStr(ctx, fn, "__mhWasmFuncIndex", JS_NewUint32(ctx, funcIndex), JS_PROP_CONFIGURABLE);
    }
    return fn;
}

JSValue jsModuleConstructor(JSContext* ctx, JSValueConst newTarget, int argc, JSValueConst* argv)
{
    if (JS_IsUndefined(newTarget))
        return JS_ThrowTypeError(ctx, "WebAssembly.Module must be called with new");
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.Module requires a BufferSource argument");

    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return JS_EXCEPTION;

    Error err;
    Ref<Module> mod = Module::compile(bytes, len, err);
    if (!mod)
        return throwWasmError(ctx, err);

    return wrapModuleObject(ctx, move(mod));
}

JSValue jsModuleExports(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.Module.exports requires a Module");
    auto* handle = static_cast<JsModuleHandle*>(JS_GetOpaque2(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return JS_EXCEPTION;

    JSValue arr = JS_NewArray(ctx);
    const auto& exps = handle->module->exports();
    for (usize i = 0; i < exps.size(); ++i) {
        JSValue item = JS_NewObject(ctx);
        JS_SetPropertyStr(ctx, item, "name", JS_NewStringLen(ctx, exps[i].name.data(), exps[i].name.size()));
        JS_SetPropertyStr(ctx, item, "kind", JS_NewString(ctx, externalKindString(exps[i].kind)));
        JS_SetPropertyUint32(ctx, arr, static_cast<uint32_t>(i), item);
    }
    return arr;
}

JSValue jsModuleImports(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.Module.imports requires a Module");
    auto* handle = static_cast<JsModuleHandle*>(JS_GetOpaque2(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return JS_EXCEPTION;

    JSValue arr = JS_NewArray(ctx);
    const auto& imps = handle->module->imports();
    for (usize i = 0; i < imps.size(); ++i) {
        JSValue item = JS_NewObject(ctx);
        JS_SetPropertyStr(ctx, item, "module", JS_NewStringLen(ctx, imps[i].moduleName.data(), imps[i].moduleName.size()));
        JS_SetPropertyStr(ctx, item, "name", JS_NewStringLen(ctx, imps[i].fieldName.data(), imps[i].fieldName.size()));
        JS_SetPropertyStr(ctx, item, "kind", JS_NewString(ctx, externalKindString(imps[i].kind)));
        JS_SetPropertyUint32(ctx, arr, static_cast<uint32_t>(i), item);
    }
    return arr;
}

JSValue jsModuleCustomSections(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    if (argc < 2)
        return JS_ThrowTypeError(ctx, "WebAssembly.Module.customSections requires (module, sectionName)");
    auto* handle = static_cast<JsModuleHandle*>(JS_GetOpaque2(ctx, argv[0], cls.moduleId));
    if (!handle || !handle->module)
        return JS_EXCEPTION;

    size_t nameLen = 0;
    const char* nameStr = JS_ToCStringLen(ctx, &nameLen, argv[1]);
    if (!nameStr)
        return JS_EXCEPTION;

    JSValue arr = JS_NewArray(ctx);
    uint32_t outIdx = 0;
    const auto& sections = handle->module->customSections();
    const u8* modBytes = handle->module->bytes().data();
    for (usize i = 0; i < sections.size(); ++i) {
        if (sections[i].name.size() == nameLen && memcmp(sections[i].name.data(), nameStr, nameLen) == 0) {
            JSValue ab = JS_NewArrayBufferCopy(ctx, modBytes + sections[i].payloadOffset, sections[i].payloadLength);
            JS_SetPropertyUint32(ctx, arr, outIdx++, ab);
        }
    }
    JS_FreeCString(ctx, nameStr);
    return arr;
}

bool toPageCount(JSContext* ctx, JSValueConst input, u32& pages)
{
    double value = 0;
    if (JS_IsException(input) || JS_ToFloat64(ctx, &value, input) < 0)
        return false;
    if (!(value >= 0 && value <= 4294967295.0)) {
        JS_ThrowTypeError(ctx, "WebAssembly page count is outside the unsigned 32-bit range");
        return false;
    }
    pages = static_cast<u32>(value);
    return true;
}

JSValue jsMemoryConstructor(JSContext* ctx, JSValueConst newTarget, int argc, JSValueConst* argv)
{
    if (JS_IsUndefined(newTarget))
        return JS_ThrowTypeError(ctx, "WebAssembly.Memory must be called with new");
    if (argc < 1 || !JS_IsObject(argv[0]))
        return JS_ThrowTypeError(ctx, "WebAssembly.Memory requires a descriptor object");

    JSValue initVal = JS_GetPropertyStr(ctx, argv[0], "initial");
    if (JS_IsUndefined(initVal)) {
        JS_FreeValue(ctx, initVal);
        initVal = JS_GetPropertyStr(ctx, argv[0], "minimum");
    }
    if (JS_IsUndefined(initVal))
        return JS_ThrowTypeError(ctx, "WebAssembly.Memory descriptor requires 'initial'");

    uint32_t initial = 0;
    if (!toPageCount(ctx, initVal, initial)) {
        JS_FreeValue(ctx, initVal);
        return JS_EXCEPTION;
    }
    JS_FreeValue(ctx, initVal);

    Limits lim {};
    lim.initial = initial;

    JSValue maxVal = JS_GetPropertyStr(ctx, argv[0], "maximum");
    if (!JS_IsUndefined(maxVal)) {
        uint32_t maximum = 0;
        if (!toPageCount(ctx, maxVal, maximum)) {
            JS_FreeValue(ctx, maxVal);
            return JS_EXCEPTION;
        }
        if (maximum < initial) {
            JS_FreeValue(ctx, maxVal);
            return JS_ThrowRangeError(ctx, "WebAssembly.Memory maximum cannot be less than initial");
        }
        lim.hasMax = true;
        lim.maximum = maximum;
    }
    JS_FreeValue(ctx, maxVal);

    JSValue sharedVal = JS_GetPropertyStr(ctx, argv[0], "shared");
    if (JS_IsException(sharedVal))
        return JS_EXCEPTION;
    lim.isShared = JS_ToBool(ctx, sharedVal) > 0;
    JS_FreeValue(ctx, sharedVal);
    if (lim.isShared && !lim.hasMax)
        return JS_ThrowTypeError(ctx, "Shared WebAssembly.Memory requires a maximum");

    if (lim.initial > 65536 || (lim.hasMax && lim.maximum > 65536))
        return JS_ThrowRangeError(ctx, "WebAssembly memory exceeds its address space");
    Error err;
    Ref<Memory> mem = Memory::create(lim, err);
    if (!mem)
        return JS_ThrowRangeError(ctx, "%s", err.message);

    return wrapMemoryObject(ctx, move(mem));
}

JSValue jsMemoryBufferGetter(JSContext* ctx, JSValueConst thisVal, int, JSValueConst*)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsMemoryHandle*>(JS_GetOpaque2(ctx, thisVal, cls.memoryId));
    if (!handle || !handle->memory)
        return JS_EXCEPTION;

    if (!JS_IsUndefined(handle->cachedBuffer))
        return JS_DupValue(ctx, handle->cachedBuffer);

    Ref<Memory> retained = Ref<Memory>::retain(handle->memory.get());
    const bool shared = handle->memory->limits().isShared;
    JSValue ab = JS_NewArrayBuffer(
        ctx,
        handle->memory->data(),
        handle->memory->byteLength(),
        0,
        &wasmBufferRealloc,
        retained.get(),
        shared);
    if (JS_IsException(ab))
        return JS_EXCEPTION;
    (void)retained.leak();

    if (shared) {
        if (JS_PreventExtensions(ctx, ab) < 0) {
            JS_FreeValue(ctx, ab);
            return JS_EXCEPTION;
        }
    } else {
        JS_PreventArrayBufferTransfer(ab);
    }
    handle->cachedBuffer = JS_DupValue(ctx, ab);
    return ab;
}

JSValue jsMemoryGrow(JSContext* ctx, JSValueConst thisVal, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsMemoryHandle*>(JS_GetOpaque2(ctx, thisVal, cls.memoryId));
    if (!handle || !handle->memory)
        return JS_EXCEPTION;

    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.Memory.grow requires a page count");
    u32 delta = 0;
    if (!toPageCount(ctx, argv[0], delta))
        return JS_EXCEPTION;

    i32 prev = handle->memory->grow(delta);
    if (prev < 0)
        return JS_ThrowRangeError(ctx, "WebAssembly.Memory.grow exceeds maximum pages");

    return JS_NewInt32(ctx, prev);
}

bool bindValueToTableSlot(JSContext* ctx, JsTableHandle* handle, u32 index, JSValueConst value)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    if (handle->table->type().elemType == ValType::FuncRef) {
        if (JS_IsNull(value)) {
            handle->table->setRaw(index, kNullRef);
            JS_SetPropertyUint32(ctx, handle->jsEntries, index, JS_NULL);
            return true;
        }
        JSValue instProp = JS_IsObject(value) ? JS_GetPropertyStr(ctx, value, "__mhWasmInstance") : JS_UNDEFINED;
        JSValue idxProp = JS_IsObject(value) ? JS_GetPropertyStr(ctx, value, "__mhWasmFuncIndex") : JS_UNDEFINED;
        auto* instHandle = JS_IsObject(instProp)
            ? static_cast<JsInstanceHandle*>(JS_GetOpaque(instProp, cls.instanceId))
            : nullptr;
        uint32_t fnIdx = 0;
        bool validExport = instHandle && instHandle->instance && JS_ToUint32(ctx, &fnIdx, idxProp) == 0;
        JS_FreeValue(ctx, instProp);
        JS_FreeValue(ctx, idxProp);
        if (!validExport) {
            JS_ThrowTypeError(ctx, "WebAssembly.Table of funcref requires null or an exported WebAssembly function");
            return false;
        }
        FuncRefEntry entry {};
        entry.instance = instHandle->instance.get();
        entry.funcIndex = fnIdx;
        entry.isNull = false;
        handle->table->setFunc(index, entry, static_cast<u64>(fnIdx) + 1);
        JS_SetPropertyUint32(ctx, handle->jsEntries, index, JS_DupValue(ctx, value));
        return true;
    }

    handle->table->setRaw(index, JS_IsNull(value) ? kNullRef : 1);
    JS_SetPropertyUint32(ctx, handle->jsEntries, index, JS_DupValue(ctx, value));
    return true;
}

JSValue jsTableConstructor(JSContext* ctx, JSValueConst newTarget, int argc, JSValueConst* argv)
{
    if (JS_IsUndefined(newTarget))
        return JS_ThrowTypeError(ctx, "WebAssembly.Table must be called with new");
    if (argc < 1 || !JS_IsObject(argv[0]))
        return JS_ThrowTypeError(ctx, "WebAssembly.Table requires a descriptor object");

    JSValue elemVal = JS_GetPropertyStr(ctx, argv[0], "element");
    const char* elemStr = JS_ToCString(ctx, elemVal);
    JS_FreeValue(ctx, elemVal);
    ValType elemType = ValType::FuncRef;
    bool validElem = elemStr && (strcmp(elemStr, "anyfunc") == 0 || strcmp(elemStr, "funcref") == 0 || strcmp(elemStr, "externref") == 0);
    if (elemStr && strcmp(elemStr, "externref") == 0)
        elemType = ValType::ExternRef;
    JS_FreeCString(ctx, elemStr);
    if (!validElem)
        return JS_ThrowTypeError(ctx, "WebAssembly.Table element must be 'funcref', 'anyfunc', or 'externref'");

    JSValue initVal = JS_GetPropertyStr(ctx, argv[0], "initial");
    if (JS_IsUndefined(initVal)) {
        JS_FreeValue(ctx, initVal);
        initVal = JS_GetPropertyStr(ctx, argv[0], "minimum");
    }
    uint32_t initial = 0;
    if (JS_IsUndefined(initVal) || JS_ToUint32(ctx, &initial, initVal) < 0) {
        JS_FreeValue(ctx, initVal);
        return JS_ThrowTypeError(ctx, "WebAssembly.Table requires 'initial'");
    }
    JS_FreeValue(ctx, initVal);

    TableType tt {};
    tt.elemType = elemType;
    tt.limits.initial = initial;

    JSValue maxVal = JS_GetPropertyStr(ctx, argv[0], "maximum");
    if (!JS_IsUndefined(maxVal)) {
        uint32_t maximum = 0;
        if (JS_ToUint32(ctx, &maximum, maxVal) < 0) {
            JS_FreeValue(ctx, maxVal);
            return JS_EXCEPTION;
        }
        if (maximum < initial) {
            JS_FreeValue(ctx, maxVal);
            return JS_ThrowRangeError(ctx, "WebAssembly.Table maximum < initial");
        }
        tt.limits.hasMax = true;
        tt.limits.maximum = maximum;
    }
    JS_FreeValue(ctx, maxVal);

    Error err;
    Ref<Table> tbl = Table::create(tt, err);
    if (!tbl)
        return JS_ThrowRangeError(ctx, "%s", err.message);

    JSValue obj = wrapTableObject(ctx, move(tbl));
    if (JS_IsException(obj))
        return obj;

    if (argc >= 2 && !JS_IsUndefined(argv[1])) {
        RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
        auto* handle = static_cast<JsTableHandle*>(JS_GetOpaque(obj, cls.tableId));
        for (u32 i = 0; i < initial; ++i) {
            if (!bindValueToTableSlot(ctx, handle, i, argv[1])) {
                JS_FreeValue(ctx, obj);
                return JS_EXCEPTION;
            }
        }
    }
    return obj;
}

JSValue jsTableLengthGetter(JSContext* ctx, JSValueConst thisVal, int, JSValueConst*)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsTableHandle*>(JS_GetOpaque2(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return JS_EXCEPTION;
    return JS_NewUint32(ctx, handle->table->size());
}

JSValue jsTableGet(JSContext* ctx, JSValueConst thisVal, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsTableHandle*>(JS_GetOpaque2(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return JS_EXCEPTION;

    uint32_t index = 0;
    if (argc < 1 || JS_ToUint32(ctx, &index, argv[0]) < 0)
        return JS_EXCEPTION;
    if (index >= handle->table->size())
        return JS_ThrowRangeError(ctx, "WebAssembly.Table.get index out of bounds");

    if (handle->table->getRaw(index) == kNullRef)
        return JS_NULL;

    JSValue cached = JS_GetPropertyUint32(ctx, handle->jsEntries, index);
    if (!JS_IsUndefined(cached))
        return cached;
    JS_FreeValue(ctx, cached);

    const FuncRefEntry* fe = handle->table->getFunc(index);
    if (fe && !fe->isNull && fe->instance) {
        const FuncType* sig = fe->instance->module().funcSignature(fe->funcIndex);
        if (sig) {
            JSValue instObj = JS_NewObjectClass(ctx, cls.instanceId);
            auto* instH = constructAt<JsInstanceHandle>(memory::allocate(Pool::Script, sizeof(JsInstanceHandle)));
            instH->instance = Ref<Instance>::retain(fe->instance);
            instH->runtime = JS_GetRuntime(ctx);
            JS_SetOpaque(instObj, instH);
            JSValue fn = createExportedFunction(ctx, instObj, fe->funcIndex, *sig);
            JS_FreeValue(ctx, instObj);
            JS_SetPropertyUint32(ctx, handle->jsEntries, index, JS_DupValue(ctx, fn));
            return fn;
        }
    }
    return JS_NULL;
}

JSValue jsTableSet(JSContext* ctx, JSValueConst thisVal, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsTableHandle*>(JS_GetOpaque2(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return JS_EXCEPTION;

    uint32_t index = 0;
    if (argc < 1 || JS_ToUint32(ctx, &index, argv[0]) < 0)
        return JS_EXCEPTION;
    if (index >= handle->table->size())
        return JS_ThrowRangeError(ctx, "WebAssembly.Table.set index out of bounds");

    JSValueConst val = argc >= 2 ? argv[1] : (handle->table->type().elemType == ValType::FuncRef ? JS_NULL : JS_UNDEFINED);
    if (!bindValueToTableSlot(ctx, handle, index, val))
        return JS_EXCEPTION;
    return JS_UNDEFINED;
}

JSValue jsTableGrow(JSContext* ctx, JSValueConst thisVal, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsTableHandle*>(JS_GetOpaque2(ctx, thisVal, cls.tableId));
    if (!handle || !handle->table)
        return JS_EXCEPTION;

    uint32_t delta = 0;
    if (argc < 1 || JS_ToUint32(ctx, &delta, argv[0]) < 0)
        return JS_EXCEPTION;

    i32 prev = handle->table->grow(delta, kNullRef);
    if (prev < 0)
        return JS_ThrowRangeError(ctx, "WebAssembly.Table.grow exceeds maximum size");

    if (argc >= 2 && !JS_IsUndefined(argv[1])) {
        for (u32 i = static_cast<u32>(prev); i < handle->table->size(); ++i) {
            if (!bindValueToTableSlot(ctx, handle, i, argv[1]))
                return JS_EXCEPTION;
        }
    }
    return JS_NewInt32(ctx, prev);
}

JSValue jsGlobalConstructor(JSContext* ctx, JSValueConst newTarget, int argc, JSValueConst* argv)
{
    if (JS_IsUndefined(newTarget))
        return JS_ThrowTypeError(ctx, "WebAssembly.Global must be called with new");
    if (argc < 1 || !JS_IsObject(argv[0]))
        return JS_ThrowTypeError(ctx, "WebAssembly.Global requires a descriptor object");

    JSValue valProp = JS_GetPropertyStr(ctx, argv[0], "value");
    const char* valStr = JS_ToCString(ctx, valProp);
    JS_FreeValue(ctx, valProp);
    ValType vt = ValType::I32;
    bool okType = parseValTypeName(valStr, vt);
    JS_FreeCString(ctx, valStr);
    if (!okType)
        return JS_ThrowTypeError(ctx, "Unsupported WebAssembly.Global value type");

    JSValue mutProp = JS_GetPropertyStr(ctx, argv[0], "mutable");
    bool isMut = JS_ToBool(ctx, mutProp) > 0;
    JS_FreeValue(ctx, mutProp);

    Value initVal = Value::zero(vt);
    if (argc >= 2 && !JS_IsUndefined(argv[1])) {
        if (!jsToWasmValue(ctx, argv[1], vt, initVal))
            return JS_EXCEPTION;
    }

    GlobalType gt { vt, isMut };
    Ref<Global> glb = Global::create(gt, initVal);
    JSValue obj = wrapGlobalObject(ctx, move(glb));
    if (!JS_IsException(obj) && (vt == ValType::ExternRef || vt == ValType::FuncRef)) {
        RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
        auto* h = static_cast<JsGlobalHandle*>(JS_GetOpaque(obj, cls.globalId));
        h->jsRefValue = argc >= 2 ? JS_DupValue(ctx, argv[1]) : JS_NULL;
    }
    return obj;
}

JSValue jsGlobalValueGetter(JSContext* ctx, JSValueConst thisVal, int, JSValueConst*)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsGlobalHandle*>(JS_GetOpaque2(ctx, thisVal, cls.globalId));
    if (!handle || !handle->global)
        return JS_EXCEPTION;

    ValType vt = handle->global->type().type;
    if ((vt == ValType::ExternRef || vt == ValType::FuncRef) && !JS_IsUndefined(handle->jsRefValue))
        return JS_DupValue(ctx, handle->jsRefValue);
    return wasmToJsValue(ctx, handle->global->get(), vt);
}

JSValue jsGlobalValueSetter(JSContext* ctx, JSValueConst thisVal, int argc, JSValueConst* argv)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsGlobalHandle*>(JS_GetOpaque2(ctx, thisVal, cls.globalId));
    if (!handle || !handle->global)
        return JS_EXCEPTION;

    if (!handle->global->type().isMutable)
        return JS_ThrowTypeError(ctx, "Cannot mutate an immutable WebAssembly.Global");
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "Missing value for WebAssembly.Global setter");

    ValType vt = handle->global->type().type;
    Value v {};
    if (!jsToWasmValue(ctx, argv[0], vt, v))
        return JS_EXCEPTION;
    handle->global->set(v);
    if (vt == ValType::ExternRef || vt == ValType::FuncRef) {
        JS_FreeValue(ctx, handle->jsRefValue);
        handle->jsRefValue = JS_DupValue(ctx, argv[0]);
    }
    return JS_UNDEFINED;
}

JSValue instantiateFromModule(JSContext* ctx, Ref<Module> mod, JSValueConst importObj)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));

    if (!mod->imports().isEmpty() && (JS_IsUndefined(importObj) || !JS_IsObject(importObj)))
        return JS_ThrowTypeError(ctx, "WebAssembly.Instance requires an importObject for modules with imports");

    JSValue instObj = JS_NewObjectClass(ctx, cls.instanceId);
    if (JS_IsException(instObj))
        return instObj;

    auto* instHandle = constructAt<JsInstanceHandle>(memory::allocate(Pool::Script, sizeof(JsInstanceHandle)));
    instHandle->runtime = JS_GetRuntime(ctx);
    JS_SetOpaque(instObj, instHandle);

    HostImports hostImports {};
    hostImports.hostContext = instHandle;
    hostImports.callHostFunc = &callJsImportedFunction;

    const auto& imps = mod->imports();
    for (usize i = 0; i < imps.size(); ++i) {
        const ImportDesc& imp = imps[i];
        JSAtom modAtom = JS_NewAtomLen(ctx, imp.moduleName.data(), imp.moduleName.size());
        JSValue modNs = JS_GetProperty(ctx, importObj, modAtom);
        JS_FreeAtom(ctx, modAtom);
        if (JS_IsException(modNs)) {
            JS_FreeValue(ctx, instObj);
            return JS_EXCEPTION;
        }
        if (!JS_IsObject(modNs)) {
            JS_FreeValue(ctx, modNs);
            JS_FreeValue(ctx, instObj);
            return JS_ThrowTypeError(ctx, "Import module namespace must be an object");
        }

        JSAtom fieldAtom = JS_NewAtomLen(ctx, imp.fieldName.data(), imp.fieldName.size());
        JSValue val = JS_GetProperty(ctx, modNs, fieldAtom);
        JS_FreeAtom(ctx, fieldAtom);
        JS_FreeValue(ctx, modNs);
        if (JS_IsException(val)) {
            JS_FreeValue(ctx, instObj);
            return JS_EXCEPTION;
        }

        Error linkErr;
        switch (imp.kind) {
        case ExternalKind::Function: {
            if (!JS_IsFunction(ctx, val)) {
                JS_FreeValue(ctx, val);
                JS_FreeValue(ctx, instObj);
                linkErr.set(ErrorKind::Link, "Imported function is not callable");
                return throwWasmError(ctx, linkErr);
            }
            instHandle->importedFuncs.push(val);
            break;
        }
        case ExternalKind::Memory: {
            auto* memH = static_cast<JsMemoryHandle*>(JS_GetOpaque(val, cls.memoryId));
            if (!memH || !memH->memory) {
                JS_FreeValue(ctx, val);
                JS_FreeValue(ctx, instObj);
                linkErr.set(ErrorKind::Link, "Imported memory is not a WebAssembly.Memory");
                return throwWasmError(ctx, linkErr);
            }
            hostImports.memories.push(memH->memory);
            instHandle->memoryObjects.push(val);
            break;
        }
        case ExternalKind::Table: {
            auto* tblH = static_cast<JsTableHandle*>(JS_GetOpaque(val, cls.tableId));
            if (!tblH || !tblH->table) {
                JS_FreeValue(ctx, val);
                JS_FreeValue(ctx, instObj);
                linkErr.set(ErrorKind::Link, "Imported table is not a WebAssembly.Table");
                return throwWasmError(ctx, linkErr);
            }
            hostImports.tables.push(tblH->table);
            JS_FreeValue(ctx, val);
            break;
        }
        case ExternalKind::Global: {
            auto* glbH = JS_IsObject(val) ? static_cast<JsGlobalHandle*>(JS_GetOpaque(val, cls.globalId)) : nullptr;
            if (glbH && glbH->global) {
                hostImports.globals.push(glbH->global);
                JS_FreeValue(ctx, val);
            } else if (!imp.globalType.isMutable && imp.globalType.type != ValType::V128) {
                Value gv {};
                if (!jsToWasmValue(ctx, val, imp.globalType.type, gv)) {
                    JS_FreeValue(ctx, val);
                    JS_FreeValue(ctx, instObj);
                    return JS_EXCEPTION;
                }
                JS_FreeValue(ctx, val);
                hostImports.globals.push(Global::create(imp.globalType, gv));
            } else {
                JS_FreeValue(ctx, val);
                JS_FreeValue(ctx, instObj);
                linkErr.set(ErrorKind::Link, imp.globalType.type == ValType::V128 ? "v128 global import must be a WebAssembly.Global object" : "Mutable global import must be a WebAssembly.Global object");
                return throwWasmError(ctx, linkErr);
            }
            break;
        }
        }
    }

    instHandle->activeContext = ctx;
    Error err;
    Ref<Instance> instance = Instance::instantiate(mod, hostImports, err);
    instHandle->activeContext = nullptr;

    if (!instance) {
        bool hadJsExc = instHandle->hadJsException;
        JS_FreeValue(ctx, instObj);
        if (hadJsExc && JS_HasException(ctx))
            return JS_EXCEPTION;
        return throwWasmError(ctx, err);
    }

    instHandle->instance = move(instance);
    instHandle->instance->setHostContext(instHandle, &callJsImportedFunction);

    JSValue exportsObj = JS_NewObjectProto(ctx, JS_NULL);
    const auto& exps = mod->exports();
    for (usize i = 0; i < exps.size(); ++i) {
        const ExportDesc& exp = exps[i];
        JSValue expVal = JS_UNDEFINED;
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
            auto& objects = instHandle->memoryObjects;
            while (objects.size() <= exp.index)
                objects.push(JS_UNDEFINED);
            JSValue& cached = objects[exp.index];
            if (JS_IsUndefined(cached)) {
                JSValue memory = wrapMemoryObject(ctx, Ref<Memory>::retain(mem));
                if (JS_IsException(memory)) {
                    JS_FreeValue(ctx, exportsObj);
                    JS_FreeValue(ctx, instObj);
                    return memory;
                }
                cached = memory;
            }
            expVal = JS_DupValue(ctx, cached);
            break;
        }
        case ExternalKind::Table: {
            Table* tbl = instHandle->instance->table(exp.index);
            if (tbl)
                expVal = wrapTableObject(ctx, Ref<Table>::retain(tbl));
            break;
        }
        case ExternalKind::Global: {
            Global* glb = instHandle->instance->global(exp.index);
            if (glb)
                expVal = wrapGlobalObject(ctx, Ref<Global>::retain(glb));
            break;
        }
        }
        JSAtom nameAtom = JS_NewAtomLen(ctx, exp.name.data(), exp.name.size());
        JS_DefinePropertyValue(ctx, exportsObj, nameAtom, expVal, JS_PROP_ENUMERABLE);
        JS_FreeAtom(ctx, nameAtom);
    }
    JS_FreezeObject(ctx, exportsObj);
    instHandle->exportsObj = JS_DupValue(ctx, exportsObj);
    JS_FreeValue(ctx, exportsObj);

    return instObj;
}

JSValue jsInstanceConstructor(JSContext* ctx, JSValueConst newTarget, int argc, JSValueConst* argv)
{
    if (JS_IsUndefined(newTarget))
        return JS_ThrowTypeError(ctx, "WebAssembly.Instance must be called with new");
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.Instance requires a WebAssembly.Module");
    auto* modH = static_cast<JsModuleHandle*>(JS_GetOpaque2(ctx, argv[0], cls.moduleId));
    if (!modH || !modH->module)
        return JS_EXCEPTION;

    JSValueConst importObj = argc >= 2 ? argv[1] : JS_UNDEFINED;
    return instantiateFromModule(ctx, modH->module, importObj);
}

JSValue jsInstanceExportsGetter(JSContext* ctx, JSValueConst thisVal, int, JSValueConst*)
{
    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    auto* handle = static_cast<JsInstanceHandle*>(JS_GetOpaque2(ctx, thisVal, cls.instanceId));
    if (!handle)
        return JS_EXCEPTION;
    return JS_DupValue(ctx, handle->exportsObj);
}

JSValue jsWasmValidate(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    if (argc < 1)
        return JS_ThrowTypeError(ctx, "WebAssembly.validate requires a BufferSource");
    const u8* bytes = nullptr;
    usize len = 0;
    if (!extractBufferSource(ctx, argv[0], bytes, len))
        return JS_EXCEPTION;
    return JS_NewBool(ctx, Module::validate(bytes, len));
}

JSValue rejectCurrentExceptionAsPromise(JSContext* ctx)
{
    JSValue exc = JS_GetException(ctx);
    JSValue p = JS_NewSettledPromise(ctx, true, exc);
    JS_FreeValue(ctx, exc);
    return p;
}

JSValue jsWasmCompile(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    if (argc < 1) {
        JS_ThrowTypeError(ctx, "WebAssembly.compile requires a BufferSource");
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

    JSValue modObj = wrapModuleObject(ctx, move(mod));
    if (JS_IsException(modObj))
        return rejectCurrentExceptionAsPromise(ctx);

    JSValue p = JS_NewSettledPromise(ctx, false, modObj);
    JS_FreeValue(ctx, modObj);
    return p;
}

JSValue jsWasmInstantiate(JSContext* ctx, JSValueConst, int argc, JSValueConst* argv)
{
    if (argc < 1) {
        JS_ThrowTypeError(ctx, "WebAssembly.instantiate requires a Module or BufferSource");
        return rejectCurrentExceptionAsPromise(ctx);
    }

    RuntimeClasses cls = getOrRegisterClasses(JS_GetRuntime(ctx));
    JSValueConst importObj = argc >= 2 ? argv[1] : JS_UNDEFINED;

    auto* modH = JS_IsObject(argv[0]) ? static_cast<JsModuleHandle*>(JS_GetOpaque(argv[0], cls.moduleId)) : nullptr;
    if (modH && modH->module) {
        JSValue instObj = instantiateFromModule(ctx, modH->module, importObj);
        if (JS_IsException(instObj))
            return rejectCurrentExceptionAsPromise(ctx);
        JSValue p = JS_NewSettledPromise(ctx, false, instObj);
        JS_FreeValue(ctx, instObj);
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

    JSValue modObj = wrapModuleObject(ctx, mod);
    if (JS_IsException(modObj))
        return rejectCurrentExceptionAsPromise(ctx);

    JSValue instObj = instantiateFromModule(ctx, move(mod), importObj);
    if (JS_IsException(instObj)) {
        JS_FreeValue(ctx, modObj);
        return rejectCurrentExceptionAsPromise(ctx);
    }

    JSValue pair = JS_NewObject(ctx);
    JS_SetPropertyStr(ctx, pair, "module", modObj);
    JS_SetPropertyStr(ctx, pair, "instance", instObj);
    JSValue p = JS_NewSettledPromise(ctx, false, pair);
    JS_FreeValue(ctx, pair);
    return p;
}

void defineGetterSetter(JSContext* ctx, JSValueConst proto, const char* name, JSCFunction* getter, JSCFunction* setter)
{
    JSAtom atom = JS_NewAtom(ctx, name);
    JSValue getFn = getter ? JS_NewCFunction2(ctx, getter, name, 0, JS_CFUNC_generic, 0) : JS_UNDEFINED;
    JSValue setFn = setter ? JS_NewCFunction2(ctx, setter, name, 1, JS_CFUNC_generic, 0) : JS_UNDEFINED;
    JS_DefinePropertyGetSet(ctx, proto, atom, getFn, setFn, JS_PROP_CONFIGURABLE | JS_PROP_ENUMERABLE);
    JS_FreeAtom(ctx, atom);
}

void setToStringTag(JSContext* ctx, JSValueConst obj, const char* tag)
{
    JSValue sym = JS_NewSymbol(ctx, "Symbol.toStringTag", false);
    JS_FreeValue(ctx, sym);
    JSValue global = JS_GetGlobalObject(ctx);
    JSValue symbolCtor = JS_GetPropertyStr(ctx, global, "Symbol");
    JS_FreeValue(ctx, global);
    if (JS_IsObject(symbolCtor)) {
        JSValue tagSym = JS_GetPropertyStr(ctx, symbolCtor, "toStringTag");
        if (JS_IsSymbol(tagSym)) {
            JSAtom atom = JS_ValueToAtom(ctx, tagSym);
            JS_DefinePropertyValue(ctx, obj, atom, JS_NewString(ctx, tag), JS_PROP_CONFIGURABLE);
            JS_FreeAtom(ctx, atom);
        }
        JS_FreeValue(ctx, tagSym);
    }
    JS_FreeValue(ctx, symbolCtor);
}

const char kWasmStreamingGlue[] = R"JS(
(function(W) {
    function defineErrorConstructor(name) {
        const constructor = {
            [name]: function (message) {
                return Reflect.construct(Error, arguments, new.target || constructor);
            }
        }[name];
        Object.setPrototypeOf(constructor, Error);
        Object.defineProperty(constructor, 'prototype', {
            value: Object.create(Error.prototype, {
                constructor: { value: constructor, writable: true, configurable: true },
                name: { value: name, writable: true, configurable: true },
                message: { value: '', writable: true, configurable: true }
            }),
            writable: false,
            enumerable: false,
            configurable: false
        });
        Object.defineProperty(W, name, { value: constructor, writable: true, enumerable: false, configurable: true });
    }
    defineErrorConstructor('CompileError');
    defineErrorConstructor('LinkError');
    defineErrorConstructor('RuntimeError');

    async function readStreamingBytes(source) {
        const resp = await source;
        if (!resp || typeof resp.arrayBuffer !== 'function')
            throw new TypeError('WebAssembly streaming source must resolve to a Response');
        if ('ok' in resp && !resp.ok)
            throw new TypeError('HTTP status not OK for WebAssembly streaming response');
        if (resp.headers && typeof resp.headers.get === 'function') {
            const ct = resp.headers.get('content-type');
            if (ct && ct.toLowerCase().split(';')[0].trim() !== 'application/wasm')
                throw new TypeError('Invalid WebAssembly MIME type: ' + ct);
        }
        return await resp.arrayBuffer();
    }
    W.compileStreaming = async function compileStreaming(source) {
        const buf = await readStreamingBytes(source);
        return W.compile(buf);
    };
    W.instantiateStreaming = async function instantiateStreaming(source) {
        const importObject = arguments[1];
        const buf = await readStreamingBytes(source);
        return W.instantiate(buf, importObject);
    };
})(globalThis.WebAssembly);
)JS";

}

void registerRuntimeClasses(JSRuntime* runtime)
{
    if (runtime)
        getOrRegisterClasses(runtime);
}

void unregisterRuntimeClasses(JSRuntime* runtime)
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

bool installWebAssembly(JSContext* context)
{
    if (!context)
        return false;
    JSRuntime* rt = JS_GetRuntime(context);
    RuntimeClasses cls = getOrRegisterClasses(rt);

    JSValue wasmNs = JS_NewObject(context);
    setToStringTag(context, wasmNs, "WebAssembly");

    JSValue modProto = JS_NewObject(context);
    setToStringTag(context, modProto, "WebAssembly.Module");
    JSValue modCtor = JS_NewCFunction2(context, &jsModuleConstructor, "Module", 1, JS_CFUNC_constructor, 0);
    JS_SetConstructor(context, modCtor, modProto);
    JS_SetClassProto(context, cls.moduleId, modProto);
    JS_SetPropertyStr(context, modCtor, "exports", JS_NewCFunction(context, &jsModuleExports, "exports", 1));
    JS_SetPropertyStr(context, modCtor, "imports", JS_NewCFunction(context, &jsModuleImports, "imports", 1));
    JS_SetPropertyStr(context, modCtor, "customSections", JS_NewCFunction(context, &jsModuleCustomSections, "customSections", 2));
    JS_DefinePropertyValueStr(context, wasmNs, "Module", modCtor, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);

    JSValue instProto = JS_NewObject(context);
    setToStringTag(context, instProto, "WebAssembly.Instance");
    defineGetterSetter(context, instProto, "exports", &jsInstanceExportsGetter, nullptr);
    JSValue instCtor = JS_NewCFunction2(context, &jsInstanceConstructor, "Instance", 1, JS_CFUNC_constructor, 0);
    JS_SetConstructor(context, instCtor, instProto);
    JS_SetClassProto(context, cls.instanceId, instProto);
    JS_DefinePropertyValueStr(context, wasmNs, "Instance", instCtor, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);

    JSValue memProto = JS_NewObject(context);
    setToStringTag(context, memProto, "WebAssembly.Memory");
    defineGetterSetter(context, memProto, "buffer", &jsMemoryBufferGetter, nullptr);
    JS_SetPropertyStr(context, memProto, "grow", JS_NewCFunction(context, &jsMemoryGrow, "grow", 1));
    JSValue memCtor = JS_NewCFunction2(context, &jsMemoryConstructor, "Memory", 1, JS_CFUNC_constructor, 0);
    JS_SetConstructor(context, memCtor, memProto);
    JS_SetClassProto(context, cls.memoryId, memProto);
    JS_DefinePropertyValueStr(context, wasmNs, "Memory", memCtor, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);

    JSValue tblProto = JS_NewObject(context);
    setToStringTag(context, tblProto, "WebAssembly.Table");
    defineGetterSetter(context, tblProto, "length", &jsTableLengthGetter, nullptr);
    JS_SetPropertyStr(context, tblProto, "get", JS_NewCFunction(context, &jsTableGet, "get", 1));
    JS_SetPropertyStr(context, tblProto, "set", JS_NewCFunction(context, &jsTableSet, "set", 1));
    JS_SetPropertyStr(context, tblProto, "grow", JS_NewCFunction(context, &jsTableGrow, "grow", 1));
    JSValue tblCtor = JS_NewCFunction2(context, &jsTableConstructor, "Table", 1, JS_CFUNC_constructor, 0);
    JS_SetConstructor(context, tblCtor, tblProto);
    JS_SetClassProto(context, cls.tableId, tblProto);
    JS_DefinePropertyValueStr(context, wasmNs, "Table", tblCtor, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);

    JSValue glbProto = JS_NewObject(context);
    setToStringTag(context, glbProto, "WebAssembly.Global");
    defineGetterSetter(context, glbProto, "value", &jsGlobalValueGetter, &jsGlobalValueSetter);
    JS_SetPropertyStr(context, glbProto, "valueOf", JS_NewCFunction(context, &jsGlobalValueGetter, "valueOf", 0));
    JSValue glbCtor = JS_NewCFunction2(context, &jsGlobalConstructor, "Global", 1, JS_CFUNC_constructor, 0);
    JS_SetConstructor(context, glbCtor, glbProto);
    JS_SetClassProto(context, cls.globalId, glbProto);
    JS_DefinePropertyValueStr(context, wasmNs, "Global", glbCtor, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);

    JS_DefinePropertyValueStr(context, wasmNs, "validate", JS_NewCFunction(context, &jsWasmValidate, "validate", 1), JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE | JS_PROP_ENUMERABLE);
    JS_DefinePropertyValueStr(context, wasmNs, "compile", JS_NewCFunction(context, &jsWasmCompile, "compile", 1), JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE | JS_PROP_ENUMERABLE);
    JS_DefinePropertyValueStr(context, wasmNs, "instantiate", JS_NewCFunction(context, &jsWasmInstantiate, "instantiate", 1), JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE | JS_PROP_ENUMERABLE);

    JSValue global = JS_GetGlobalObject(context);
    JS_DefinePropertyValueStr(context, global, "WebAssembly", wasmNs, JS_PROP_WRITABLE | JS_PROP_CONFIGURABLE);
    JS_FreeValue(context, global);

    JSValue glueRes = JS_Eval(context, kWasmStreamingGlue, sizeof(kWasmStreamingGlue) - 1, "<wasm-init>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    if (JS_IsException(glueRes)) {
        JS_FreeValue(context, JS_GetException(context));
        return false;
    }
    JS_FreeValue(context, glueRes);
    return true;
}

}
