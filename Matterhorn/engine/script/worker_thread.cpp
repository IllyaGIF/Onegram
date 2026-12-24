#include "script/worker_thread.h"

#include "crypto/web_crypto.h"
#include "platform/clock.h"
#include "net/cors.h"
#include "script/text_codec.h"
#include "wasm/wasm_js.h"

#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

namespace mh::script {

namespace {

constexpr usize kMaximumQueued = 4u << 20;
constexpr usize kMaximumMessages = 64;
constexpr usize kMaximumTimers = 256;
constexpr usize kWorkerStack = 1u << 20;

const char kPrelude[] =
#include "script/worker_prelude.inc"
;

enum Native {
    Register,
    Send,
    Close,
    Location,
    Name,
    Navigator,
    Now,
    ArmTimer,
    ClearTimer,
    Detach,
    PlatformObject,
    Fetch,
    DecodeUtf8,
    EncodeUtf8,
};

constexpr const char* kNativeNames[] = {
    "register", "send", "close", "location", "name", "navigator", "now", "timer", "clearTimer", "detach", "platformObject",
    "fetch", "decodeUtf8", "encodeUtf8",
};

bool configurePipe(int descriptor)
{
    return fcntl(descriptor, F_SETFL, O_NONBLOCK) == 0 && fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0;
}

}

WorkerThread::~WorkerThread()
{
    stop();
    if (m_read >= 0)
        close(m_read);
    if (m_write >= 0)
        close(m_write);
}

bool WorkerThread::start(const net::Url& location, const net::Url& origin, Vector<u8, Pool::Script>&& navigator, Vector<char>&& source, Vector<char>&& name, bool module)
{
    int descriptors[2];
    if (pipe(descriptors) != 0)
        return false;
    m_read = descriptors[0];
    m_write = descriptors[1];
    if (!configurePipe(m_read) || !configurePipe(m_write))
        return false;
    m_location = location.clone();
    m_scriptName.append(location.href().data(), location.href().length());
    m_scriptName.push(0);
    net::serializeOrigin(origin, m_origin);
    m_navigator = move(navigator);
    m_name = move(name);
    m_module = module;
    m_source = move(source);
    m_source.push(0);
    return m_thread.start(&WorkerThread::run, this, kWorkerStack, "matterhorn.worker");
}

void WorkerThread::notify()
{
    const u8 signal = 1;
    while (write(m_write, &signal, 1) < 0 && errno == EINTR) {
    }
}

bool WorkerThread::post(const u8* bytes, usize size, MessageKind kind)
{
    platform::MutexLocker locker(m_mutex);
    if (closing() || m_finished)
        return true;
    if (size > maximumMessage)
        return false;
    if (kind != MessageKind::Fetch && (m_incomingBytes + size > kMaximumQueued || m_incoming.size() >= kMaximumMessages))
        return false;
    Message entry;
    entry.kind = kind;
    entry.bytes.append(bytes, size);
    m_incoming.push(move(entry));
    m_incomingBytes += size;
    m_wake.signal();
    return true;
}

void WorkerThread::stop()
{
    {
        platform::MutexLocker locker(m_mutex);
        __atomic_store_n(&m_stop, true, __ATOMIC_RELEASE);
        m_wake.signal();
    }
    if (m_thread.isRunning())
        m_thread.join();
}

void WorkerThread::drain(Vector<Message, Pool::Script>& messages, bool& finished)
{
    u8 buffer[128];
    for (;;) {
        isize count = read(m_read, buffer, sizeof(buffer));
        if (count > 0 || (count < 0 && errno == EINTR))
            continue;
        break;
    }
    platform::MutexLocker locker(m_mutex);
    messages = move(m_outgoing);
    m_outgoingBytes = 0;
    finished = m_finished;
}

bool WorkerThread::enqueue(const u8* bytes, usize length, MessageKind kind)
{
    {
        platform::MutexLocker locker(m_mutex);
        if (m_outgoingBytes + length > kMaximumQueued || length > maximumMessage || m_outgoing.size() >= kMaximumMessages)
            return false;
        Message entry;
        entry.bytes.append(bytes, length);
        entry.kind = kind;
        m_outgoing.push(move(entry));
        m_outgoingBytes += length;
    }
    notify();
    return true;
}

void WorkerThread::report(JSContext* context)
{
    JSValue error = JS_GetException(context);
    if (!interrupted()) {
        size_t length = 0;
        const char* message = JS_ToCStringLen(context, &length, error);
        if (message) {
            usize limit = length < 8192 ? length : 8192;
            enqueue(reinterpret_cast<const u8*>(message), limit, MessageKind::Error);
            JS_FreeCString(context, message);
        } else {
            JS_FreeValue(context, JS_GetException(context));
            constexpr char fallback[] = "Worker script error";
            enqueue(reinterpret_cast<const u8*>(fallback), sizeof(fallback) - 1, MessageKind::Error);
        }
    }
    JS_FreeValue(context, error);
}

int WorkerThread::interrupted(JSRuntime*, void* opaque)
{
    return static_cast<WorkerThread*>(opaque)->interrupted();
}

JSValue WorkerThread::native(JSContext* context, JSValueConst, int count, JSValueConst* args, int operation)
{
    WorkerThread& worker = *static_cast<WorkerThread*>(JS_GetContextOpaque(context));
    JSValueConst first = count ? args[0] : JS_UNDEFINED;
    switch (operation) {
    case Register:
        if (JS_IsFunction(context, first)) {
            JS_FreeValue(context, worker.m_dispatcher);
            worker.m_dispatcher = JS_DupValue(context, first);
        }
        return JS_UNDEFINED;
    case Send:
    case Fetch: {
        size_t length = 0;
        u8* bytes = JS_WriteObject(context, &length, first, JS_WRITE_OBJ_REFERENCE);
        if (!bytes) {
            JS_FreeValue(context, JS_GetException(context));
            return JS_NewInt32(context, 1);
        }
        bool queued = worker.enqueue(bytes, length, operation == Fetch ? MessageKind::Fetch : MessageKind::Data);
        js_free(context, bytes);
        return JS_NewInt32(context, queued ? 0 : 2);
    }
    case Close:
        __atomic_store_n(&worker.m_selfClosing, true, __ATOMIC_RELEASE);
        return JS_UNDEFINED;
    case Location: {
        JSValue result = JS_NewObject(context);
        if (JS_IsException(result))
            return result;
        const auto& url = worker.m_location;
        const StringView values[] = { url.href(), StringView(worker.m_origin.data(), worker.m_origin.size()), url.host(), url.hostname(),
            url.pathname(), url.search().length() > 1 ? url.search() : StringView(), url.hash().length() > 1 ? url.hash() : StringView() };
        constexpr const char* names[] = { "href", "origin", "host", "hostname", "pathname", "search", "hash" };
        for (usize index = 0; index < sizeof(names) / sizeof(names[0]); ++index)
            JS_SetPropertyStr(context, result, names[index], JS_NewStringLen(context, values[index].data(), values[index].length()));
        JS_SetPropertyStr(context, result, "scheme", JS_NewStringLen(context, url.scheme().data(), url.scheme().length()));
        JS_SetPropertyStr(context, result, "port", url.hasPort() ? JS_NewInt32(context, url.port()) : JS_NewString(context, ""));
        return result;
    }
    case Name:
        return JS_NewStringLen(context, worker.m_name.data(), worker.m_name.size());
    case Navigator:
        return JS_ReadObject(context, worker.m_navigator.data(), worker.m_navigator.size(), 0);
    case Now:
        return JS_NewFloat64(context, platform::monotonicMicroseconds() / 1000.0);
    case ArmTimer: {
        u32 delay = 0;
        if (count < 4 || JS_ToUint32(context, &delay, args[1]) < 0)
            return JS_EXCEPTION;
        if (worker.m_timers.size() >= kMaximumTimers || !worker.m_nextTimer)
            return JS_ThrowRangeError(context, "Too many worker timers");
        bool repeat = JS_ToBool(context, args[3]) > 0;
        if (repeat && delay < 4)
            delay = 4;
        u32 id = worker.m_nextTimer++;
        worker.m_timers.push(Timer { JS_DupValue(context, first), JS_DupValue(context, args[2]), platform::monotonicMilliseconds() + delay, id, repeat ? delay : 0 });
        return JS_NewUint32(context, id);
    }
    case ClearTimer: {
        u32 id = 0;
        if (JS_ToUint32(context, &id, first) < 0)
            return JS_EXCEPTION;
        for (usize index = 0; index < worker.m_timers.size(); ++index) {
            if (worker.m_timers[index].id != id)
                continue;
            worker.releaseTimer(context, worker.m_timers[index]);
            worker.m_timers.remove(index);
            break;
        }
        return JS_UNDEFINED;
    }
    case Detach:
        JS_DetachArrayBuffer(context, first);
        return JS_UNDEFINED;
    case PlatformObject:
        return JS_NewObjectClass(context, worker.m_platformClass);
    case DecodeUtf8: {
        size_t length = 0;
        u8* data = JS_GetArrayBuffer(context, &length, first);
        if (!data)
            return JS_EXCEPTION;
        if (length >= 3 && data[0] == 0xef && data[1] == 0xbb && data[2] == 0xbf) {
            data += 3;
            length -= 3;
        }
        return decodeUtf8String(context, data, length, false);
    }
    case EncodeUtf8:
        return encodeUtf8Buffer(context, first);
    default:
        return JS_UNDEFINED;
    }
}

void WorkerThread::releaseTimer(JSContext* context, const Timer& timer)
{
    JS_FreeValue(context, timer.callback);
    JS_FreeValue(context, timer.arguments);
}

void WorkerThread::callTimer(JSContext* context, const Timer& timer)
{
    JSValue length = JS_GetPropertyStr(context, timer.arguments, "length");
    u32 count = 0;
    int status = JS_ToUint32(context, &count, length);
    JS_FreeValue(context, length);
    if (status < 0) {
        report(context);
        return;
    }
    Vector<JSValue, Pool::Script> args;
    for (u32 index = 0; index < count; ++index)
        args.push(JS_GetPropertyUint32(context, timer.arguments, index));
    JSValue result = JS_Call(context, timer.callback, JS_UNDEFINED, static_cast<int>(args.size()), args.data());
    for (JSValue value : args)
        JS_FreeValue(context, value);
    if (JS_IsException(result))
        report(context);
    JS_FreeValue(context, result);
}

void WorkerThread::runJobs(JSContext* context)
{
    JSRuntime* runtime = JS_GetRuntime(context);
    while (!closing()) {
        JSContext* job = nullptr;
        int result = JS_ExecutePendingJob(runtime, &job);
        if (!result)
            return;
        if (result < 0 && job)
            report(job);
    }
}

void WorkerThread::run(void* opaque)
{
    WorkerThread& worker = *static_cast<WorkerThread*>(opaque);
    worker.run();
    {
        platform::MutexLocker locker(worker.m_mutex);
        worker.m_finished = true;
        worker.m_incoming.clear();
        worker.m_incomingBytes = 0;
    }
    worker.notify();
}

JSValue WorkerThread::evaluateEntry(JSContext* context)
{
    if (!m_module)
        return JS_Eval(context, m_source.data(), m_source.size() - 1, m_scriptName.data(), JS_EVAL_TYPE_GLOBAL);

    JSValue entry = JS_Eval(context, m_source.data(), m_source.size() - 1, m_scriptName.data(),
        JS_EVAL_TYPE_MODULE | JS_EVAL_FLAG_COMPILE_ONLY);
    if (JS_IsException(entry))
        return entry;
    auto* definition = static_cast<JSModuleDef*>(JS_VALUE_GET_PTR(entry));
    JSValue meta = JS_GetImportMeta(context, definition);
    const int installed = JS_IsException(meta) ? -1
        : JS_DefinePropertyValueStr(context, meta, "url", JS_NewString(context, m_scriptName.data()), JS_PROP_C_W_E);
    JS_FreeValue(context, meta);
    if (installed < 0) {
        JS_FreeValue(context, entry);
        return JS_EXCEPTION;
    }
    return JS_EvalFunction(context, entry);
}

void WorkerThread::run()
{
    JSRuntime* runtime = JS_NewRuntime();
    JSContext* context = nullptr;
    if (runtime) {
        JS_SetMemoryLimit(runtime, 24u << 20);
        JS_SetMaxStackSize(runtime, kWorkerStack / 2);
        JS_SetInterruptHandler(runtime, &WorkerThread::interrupted, this);
        constexpr JSClassDef platformClass { "WorkerPlatformObject", nullptr, nullptr, nullptr, nullptr };
        JS_NewClassID(runtime, &m_platformClass);
        if (JS_NewClass(runtime, m_platformClass, &platformClass) == 0)
            context = JS_NewContext(runtime);
    }
    if (!context) {
        constexpr char message[] = "Worker runtime could not be initialized";
        enqueue(reinterpret_cast<const u8*>(message), sizeof(message) - 1, MessageKind::Error);
        if (runtime)
            JS_FreeRuntime(runtime);
        return;
    }
    JS_SetContextOpaque(context, this);
    JS_AddIntrinsicDOMException(context);
    JSValue global = JS_GetGlobalObject(context);
    JSValue host = JS_NewObject(context);
    for (int index = 0; index < static_cast<int>(sizeof(kNativeNames) / sizeof(kNativeNames[0])); ++index)
        JS_SetPropertyStr(context, host, kNativeNames[index], JS_NewCFunctionMagic(context, &WorkerThread::native, kNativeNames[index], 0, JS_CFUNC_generic_magic, index));
    JS_SetPropertyStr(context, global, "__mhWorkerNative", host);
    JS_FreeValue(context, global);
    JSValue setup = JS_Eval(context, kPrelude, sizeof(kPrelude) - 1, "<worker>", JS_EVAL_TYPE_GLOBAL | JS_EVAL_FLAG_NATIVE_CODE);
    bool ready = !JS_IsException(setup);
    if (!ready)
        report(context);
    JS_FreeValue(context, setup);
    if (ready) {
        wasm::installWebAssembly(context);
        crypto::installWebCrypto(context);
    }
    if (ready && !closing()) {
        JSValue result = evaluateEntry(context);
        if (JS_IsException(result)) {
            report(context);
            ready = false;
        }
        JS_FreeValue(context, result);
    }
    m_source = Vector<char>();
    runJobs(context);
    bool ranTimer = false;
    while (ready && !closing()) {
        u64 now = platform::monotonicMilliseconds();
        usize next = m_timers.size();
        for (usize index = 0; index < m_timers.size(); ++index) {
            if (next == m_timers.size() || m_timers[index].deadline < m_timers[next].deadline)
                next = index;
        }
        bool timerDue = next < m_timers.size() && m_timers[next].deadline <= now;
        if (timerDue && ranTimer) {
            platform::MutexLocker locker(m_mutex);
            timerDue = m_incoming.isEmpty();
        }
        if (timerDue) {
            ranTimer = true;
            Timer timer = m_timers[next];
            if (timer.interval) {
                m_timers[next].deadline = now + timer.interval;
                JS_DupValue(context, timer.callback);
                JS_DupValue(context, timer.arguments);
            } else {
                m_timers.remove(next);
            }
            callTimer(context, timer);
            releaseTimer(context, timer);
            runJobs(context);
            continue;
        }
        Message message;
        {
            platform::MutexLocker locker(m_mutex);
            if (closing())
                break;
            if (m_incoming.isEmpty()) {
                if (next == m_timers.size())
                    m_wake.wait(m_mutex);
                else {
                    u64 delay = m_timers[next].deadline - now;
                    m_wake.waitFor(m_mutex, static_cast<u32>(delay > 0x7fffffff ? 0x7fffffff : delay));
                }
                continue;
            }
            message = move(m_incoming[0]);
            m_incoming.remove(0);
            m_incomingBytes -= message.bytes.size();
        }
        ranTimer = false;
        JSValue decoded = JS_ReadObject(context, message.bytes.data(), message.bytes.size(), JS_READ_OBJ_REFERENCE);
        bool failed = JS_IsException(decoded);
        if (failed) {
            JS_FreeValue(context, JS_GetException(context));
            decoded = JS_UNDEFINED;
        }
        const int kind = message.kind == MessageKind::Fetch ? 2 : failed ? 1 : 0;
        JSValue args[] = { JS_NewInt32(context, kind), decoded };
        JSValue result = JS_Call(context, m_dispatcher, JS_UNDEFINED, 2, args);
        JS_FreeValue(context, decoded);
        if (JS_IsException(result))
            report(context);
        JS_FreeValue(context, result);
        runJobs(context);
    }
    for (const Timer& timer : m_timers)
        releaseTimer(context, timer);
    m_timers.clear();
    JS_FreeValue(context, m_dispatcher);
    JS_DiscardPendingJobs(runtime, context);
    JS_FreeContext(context);
    wasm::unregisterRuntimeClasses(runtime);
    JS_FreeRuntime(runtime);
}

}
