#include "script/worker_thread.h"

#include "script/cache_store.h"

#include "crypto/web_crypto.h"
#include "platform/clock.h"
#include "net/cors.h"
#include "net/blob_url.h"
#include "net/websocket.h"
#include "script/compression.h"
#include "script/text_codec.h"
#include "script/web_data.h"
#include "wasm/wasm_js.h"

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

namespace mh::script {

namespace {

constexpr usize kMaximumTimers = 4096;
constexpr usize kWorkerStack = 1u << 20;
constexpr char kJsonSuffix[] = "\njson";

const char kPrelude[] =
#include "script/worker_prelude.inc"
;

js::CodeCache* compiledPrelude;

js::Value evaluatePrelude(js::Context* context)
{
    const js::CodeCache* known = __atomic_load_n(&compiledPrelude, __ATOMIC_ACQUIRE);
    js::CodeCache cache = known ? *known : js::CodeCache {};
    const js::Value code = js::compile(context, kPrelude, sizeof(kPrelude) - 1, "<worker>", js::CompileKind::Classic, true, &cache);
    const js::Value result = js::evaluateCompiled(context, code);
    if (known || js::isException(result))
        return result;
    cache.bytes = js::createCodeCache(context, &cache.size, code);
    if (!cache.bytes)
        return result;
    auto* created = constructAt<js::CodeCache>(memory::allocate(Pool::Script, sizeof(js::CodeCache)), cache);
    js::CodeCache* expected = nullptr;
    if (!__atomic_compare_exchange_n(&compiledPrelude, &expected, created, false, __ATOMIC_ACQ_REL, __ATOMIC_ACQUIRE)) {
        js::release(const_cast<u8*>(created->bytes));
        memory::deallocate(Pool::Script, created, sizeof(js::CodeCache));
    }
    return result;
}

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
    ImportScripts,
    SendNetwork,
    WaitNetwork,
    BlobAddress,
    ReportError,
    FirstIndexedDB,
    LastIndexedDB = FirstIndexedDB + static_cast<int>(IndexedDBCommand::Write),
    FirstIntl,
    LastIntl = FirstIntl + static_cast<int>(IntlOperation::TimeZone),
    FirstWebData,
};

constexpr const char* kNativeNames[] = {
    "register", "send", "close", "location", "name", "navigator", "now", "setTimer", "clearTimer", "importScripts",
    "sendNetwork", "waitNetwork", "blobAddress", "reportError",
    "idbConnection", "idbLock", "idbUnlock", "idbRead", "idbWrite",
    "installIntl", "privateKey", "collatorLocales", "collator", "collatorCompare", "intlData", "numberFormat", "formatNumber", "dateFormat", "formatDate", "timeZone",
    "urlParts", "setUrlPart", "parseForm", "mimeType", "extractMimeType", "encodeUtf8", "decodeUtf8", "encodeUtf8Into",
    "textEncoding", "textDecoder", "decodeLegacyText", "decodeResponseText", "matchesIntegrity", "errorSite", "copyEvent", "defineTrusted", "detachBuffer", "isBuffer", "randomValues", "encodeText", "streamLibrary", "defineLazy", "runMicrotasks", "compressor", "compress",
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

bool WorkerThread::start(const net::Url& location, const net::Url& origin, Vector<u8, Pool::Script>&& navigator, Vector<char>&& source, Vector<char>&& name, const char* profile, Vector<char, Pool::Network>&& storageKey, bool module, bool secure)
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
    m_profile.append(profile, strlen(profile) + 1);
    m_storageKey = move(storageKey);
    m_navigator = move(navigator);
    m_name = move(name);
    m_module = module;
    m_secure = secure;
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
    if (kind != MessageKind::Network && (m_incomingBytes + size > maximumQueued || m_incoming.size() >= maximumMessages))
        return false;
    Message entry;
    entry.kind = kind;
    entry.bytes.append(bytes, size);
    m_incoming.push(move(entry));
    m_incomingBytes += size;
    m_wake.signal();
    return true;
}

void WorkerThread::provide(Vector<Source, Pool::Script>&& sources)
{
    platform::MutexLocker locker(m_mutex);
    m_provided = move(sources);
    m_hasProvided = true;
    m_wake.signal();
}

bool WorkerThread::requestSources(const Vector<char>& addresses, MessageKind kind, Vector<Source, Pool::Script>& sources)
{
    if (!enqueue(reinterpret_cast<const u8*>(addresses.data()), addresses.size(), kind))
        return false;
    platform::MutexLocker locker(m_mutex);
    while (!m_hasProvided && !interrupted())
        m_wake.wait(m_mutex);
    if (!m_hasProvided)
        return false;
    m_hasProvided = false;
    sources = move(m_provided);
    return true;
}

js::Value WorkerThread::importScripts(js::Context* context, js::Value values)
{
    if (m_module)
        return js::throwTypeError(context, "Module workers cannot use importScripts");
    u32 count = 0;
    if (js::toUint32(context, &count, js::property(context, values, "length")) < 0)
        return js::kException;
    Vector<char> addresses;
    for (u32 index = 0; index < count; ++index) {
        size_t length = 0;
        const char* text = js::toCStringLen(context, &length, js::element(context, values, index));
        if (!text)
            return js::kException;
        net::Url url;
        const bool valid = net::Url::parse(StringView(text, length), &m_location, url);
        js::freeCString(context, text);
        if (!valid)
            return js::throwDOMException(context, "SyntaxError", "The script address is not valid");
        addresses.append(url.href().data(), url.href().length());
        addresses.push('\n');
    }
    if (!count)
        return js::kUndefined;
    Vector<Source, Pool::Script> sources;
    const bool answered = requestSources(addresses, MessageKind::ImportScripts, sources);
    for (auto& source : sources) {
        if (!source.loaded)
            return js::throwDOMException(context, "NetworkError", "The script could not be loaded");
        source.address.push(0);
        source.text.push(0);
        const js::Value result = js::evaluateCompiled(context,
            js::compile(context, source.text.data(), source.text.size() - 1, source.address.data(), js::CompileKind::Classic));
        if (js::isException(result))
            return result;
    }
    return answered ? js::kUndefined : js::throwDOMException(context, "NetworkError", "The script could not be loaded");
}

char* WorkerThread::normalizeModule(js::Context* context, const char* base, const char* name, js::Value attributes)
{
    bool json = false;
    if (js::isObject(attributes)) {
        const js::Value type = js::property(context, attributes, "type");
        const char* text = js::isUndefined(type) ? nullptr : js::toCString(context, type);
        json = text && !strcmp(text, "json");
        if (text)
            js::freeCString(context, text);
        if (!json) {
            js::throwTypeError(context, "This module import type is not supported in workers");
            return nullptr;
        }
    }
    const auto& worker = *static_cast<WorkerThread*>(js::contextOpaque(context));
    net::Url parent, url;
    const StringView specifier = StringView::fromCString(name);
    const bool relative = specifier.startsWith("/") || specifier.startsWith("./") || specifier.startsWith("../");
    const bool based = relative && net::Url::parse(StringView::fromCString(base), nullptr, parent);
    if (!net::Url::parse(specifier, relative ? based ? &parent : &worker.m_location : nullptr, url)) {
        js::throwTypeError(context, "Failed to resolve module specifier \"%s\"", name);
        return nullptr;
    }
    Vector<char> address;
    address.append(url.href().data(), url.href().length());
    if (json)
        address.append(kJsonSuffix, sizeof(kJsonSuffix) - 1);
    address.append("", 1);
    return strdup(address.data());
}

js::Value WorkerThread::compileModule(js::Context* context, StringView address, StringView text)
{
    Module module;
    module.address.append(address.data(), address.length());
    module.address.push(0);
    const js::Value code = js::compile(context, text.data(), text.length(), module.address.data(), js::CompileKind::Module);
    if (js::isException(code))
        return code;
    module.code = code;
    m_modules.push(move(module));
    return code;
}

js::Value WorkerThread::loadModule(js::Context* context, const char* name)
{
    auto& worker = *static_cast<WorkerThread*>(js::contextOpaque(context));
    for (const auto& module : worker.m_modules) {
        if (strcmp(module.address.data(), name) == 0)
            return module.code;
    }
    Vector<char> addresses;
    const StringView key = StringView::fromCString(name);
    const bool json = key.endsWith(kJsonSuffix);
    const StringView address = json ? key.substring(0, key.length() - (sizeof(kJsonSuffix) - 1)) : key;
    addresses.append(address.data(), address.length());
    addresses.push('\n');
    Vector<Source, Pool::Script> sources;
    if (!worker.requestSources(addresses, json ? MessageKind::ImportJson : MessageKind::ImportModule, sources) || sources.isEmpty() || !sources[0].loaded)
        return js::throwTypeError(context, "Failed to fetch module: %s", name);
    auto& text = sources[0].text;
    text.push(0);
    if (json) {
        const js::Value value = js::parseJson(context, text.data(), text.size() - 1, name);
        if (js::isException(value))
            return value;
        Module module;
        module.address.append(name, strlen(name) + 1);
        const js::Value code = js::valueModule(context, name, value);
        if (js::isException(code))
            return code;
        module.code = code;
        worker.m_modules.push(move(module));
        return code;
    }
    return worker.compileModule(context, StringView::fromCString(name), StringView(text.data(), text.size() - 1));
}

js::Value WorkerThread::importModule(js::Context* context, const char* base, const char* name, js::Value attributes)
{
    char* address = normalizeModule(context, base, name, attributes);
    if (!address)
        return js::kException;
    const js::Value code = loadModule(context, address);
    free(address);
    const js::Value evaluated = js::evaluateCompiled(context, code);
    if (js::isException(evaluated))
        return evaluated;
    js::Value arguments[] = { evaluated, js::moduleNamespace(context, code) };
    if (js::isException(arguments[1]))
        return arguments[1];
    const auto& worker = *static_cast<WorkerThread*>(js::contextOpaque(context));
    return js::call(context, worker.m_moduleImport, js::kUndefined, 2, arguments);
}

void WorkerThread::setPaused(bool paused)
{
    platform::MutexLocker locker(m_mutex);
    __atomic_store_n(&m_paused, paused, __ATOMIC_RELEASE);
    if (paused && m_runtime)
        js::requestInterrupt(m_runtime);
    else
        m_wake.signal();
}

void WorkerThread::waitWhilePaused()
{
    if (!__atomic_load_n(&m_paused, __ATOMIC_ACQUIRE))
        return;
    platform::MutexLocker locker(m_mutex);
    while (m_paused && !interrupted())
        m_wake.wait(m_mutex);
}

void WorkerThread::stop()
{
    {
        platform::MutexLocker locker(m_mutex);
        __atomic_store_n(&m_stop, true, __ATOMIC_RELEASE);
        if (m_runtime)
            js::requestInterrupt(m_runtime);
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
        if (m_outgoingBytes + length > maximumQueued || length > maximumMessage || m_outgoing.size() >= maximumMessages)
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

void WorkerThread::report(js::Context* context)
{
    js::Value error = js::takeException(context);
    if (m_exhausted) {
        constexpr char message[] = "\n0\n0\nWorker ran out of memory";
        enqueue(reinterpret_cast<const u8*>(message), sizeof(message) - 1, MessageKind::Error);
        return;
    }
    if (interrupted())
        return;
    if (js::isFunction(context, m_reporter)) {
        if (!js::isException(js::call(context, m_reporter, js::kUndefined, 1, &error)))
            return;
        error = js::takeException(context);
    }
    reportError(context, error);
}

void WorkerThread::reportError(js::Context* context, js::Value error)
{
    js::ErrorSite site;
    js::locateError(context, error, site);
    char position[32];
    const int length = snprintf(position, sizeof(position), "\n%u\n%u\n", site.line, site.column);
    Vector<char> text;
    text.append(site.file.data(), site.file.size());
    text.append(position, static_cast<usize>(length));
    text.append(site.message.data(), site.message.size() < 8192 ? site.message.size() : 8192);
    enqueue(reinterpret_cast<const u8*>(text.data()), text.size(), MessageKind::Error);
}

int WorkerThread::interrupted(js::Runtime*, void* opaque)
{
    auto& worker = *static_cast<WorkerThread*>(opaque);
    worker.waitWhilePaused();
    return worker.m_exhausted || worker.interrupted();
}

js::Value WorkerThread::native(js::Context* context, js::Value, int count, js::Value* args, int operation)
{
    WorkerThread& worker = *static_cast<WorkerThread*>(js::contextOpaque(context));
    js::Value first = count ? args[0] : js::kUndefined;
    switch (operation) {
    case Register:
        if (js::isFunction(context, first)) {
            worker.m_dispatcher = first;
            worker.m_moduleImport = count > 1 ? args[1] : js::kUndefined;
            worker.m_reporter = count > 2 ? args[2] : js::kUndefined;
            worker.m_platform = count > 3 ? args[3] : js::kUndefined;
        }
        return js::kUndefined;
    case Send:
    case SendNetwork: {
        size_t length = 0;
        u8* bytes = js::serialize(context, &length, first);
        if (!bytes) {
            js::takeException(context);
            return js::newInt32(context, 1);
        }
        bool queued = worker.enqueue(bytes, length, operation == SendNetwork ? MessageKind::Network : MessageKind::Data);
        js::release(bytes);
        return js::newInt32(context, queued ? 0 : 2);
    }
    case Close:
        __atomic_store_n(&worker.m_selfClosing, true, __ATOMIC_RELEASE);
        return js::kUndefined;
    case Location: {
        js::Value result = js::newObject(context);
        if (js::isException(result))
            return result;
        const auto& url = worker.m_location;
        const StringView values[] = { url.href(), StringView(worker.m_origin.data(), worker.m_origin.size()), url.host(), url.hostname(),
            url.pathname(), url.search().length() > 1 ? url.search() : StringView(), url.hash().length() > 1 ? url.hash() : StringView() };
        constexpr const char* names[] = { "href", "origin", "host", "hostname", "pathname", "search", "hash" };
        for (usize index = 0; index < sizeof(names) / sizeof(names[0]); ++index)
            js::setProperty(context, result, names[index], js::newStringLen(context, values[index].data(), values[index].length()));
        js::setProperty(context, result, "scheme", js::newStringLen(context, url.scheme().data(), url.scheme().length()));
        js::setProperty(context, result, "secure", js::newBool(context, worker.m_secure));
        js::setProperty(context, result, "port", url.hasPort() ? js::newInt32(context, url.port()) : js::newString(context, ""));
        return result;
    }
    case Name:
        return js::newStringLen(context, worker.m_name.data(), worker.m_name.size());
    case Navigator:
        return js::deserialize(context, worker.m_navigator.data(), worker.m_navigator.size());
    case Now:
        return js::newFloat64(context, platform::monotonicMicroseconds() / 1000.0);
    case ArmTimer: {
        u32 delay = 0;
        if (count < 3 || js::toUint32(context, &delay, args[1]) < 0)
            return js::kException;
        if (worker.m_timers.size() >= kMaximumTimers || !worker.m_nextTimer)
            return js::throwRangeError(context, "Too many worker timers");
        bool repeat = js::toBool(context, args[2]) > 0;
        if (repeat && delay < 4)
            delay = 4;
        u32 id = worker.m_nextTimer++;
        worker.m_timers.push(Timer { first, platform::monotonicMilliseconds() + delay, id, repeat ? delay : 0 });
        return js::newUint32(context, id);
    }
    case ClearTimer: {
        u32 id = 0;
        if (js::toUint32(context, &id, first) < 0)
            return js::kException;
        for (usize index = 0; index < worker.m_timers.size(); ++index) {
            if (worker.m_timers[index].id != id)
                continue;
            worker.m_timers.remove(index);
            break;
        }
        return js::kUndefined;
    }
    case ImportScripts:
        return worker.importScripts(context, first);
    case WaitNetwork:
        return worker.waitNetwork(context);
    case BlobAddress: {
        Vector<char, Pool::Network> address;
        if (!net::BlobUrlStore::createAddress(StringView(worker.m_origin.data(), worker.m_origin.size()), address))
            return js::throwDOMException(context, "QuotaExceededError", "Object URL storage is unavailable");
        return js::newStringLen(context, address.data(), address.size());
    }
    case ReportError:
        worker.reportError(context, first);
        return js::kUndefined;
    default:
    {
        if (operation <= LastIndexedDB) {
            const StringView key(worker.m_storageKey.data(), worker.m_storageKey.size());
            if (key == "null")
                return js::throwDOMException(context, "SecurityError", "The worker has an opaque origin");
            return worker.m_indexedDB.call(context, worker.m_profile.data(), key, static_cast<IndexedDBCommand>(operation - FirstIndexedDB), count, args);
        }
        if (operation <= LastIntl)
            return intlData(context, worker.m_intl, static_cast<IntlOperation>(operation - FirstIntl), 0, count, args);
        const auto data = static_cast<WebDataOperation>(operation - FirstWebData);
        const bool compresses = data == WebDataOperation::Compressor || data == WebDataOperation::Compress;
        return webData(context, compresses ? worker.m_compressionClass : worker.m_decoderClass, data, count, args);
    }
    }
}

js::Value WorkerThread::waitNetwork(js::Context* context)
{
    Message message;
    {
        platform::MutexLocker locker(m_mutex);
        for (;;) {
            if (closing())
                return js::kUndefined;
            usize index = 0;
            while (index < m_incoming.size() && m_incoming[index].kind != MessageKind::Network)
                ++index;
            if (index < m_incoming.size()) {
                message = move(m_incoming[index]);
                m_incoming.remove(index);
                m_incomingBytes -= message.bytes.size();
                break;
            }
            m_wake.wait(m_mutex);
        }
    }
    return js::deserialize(context, message.bytes.data(), message.bytes.size());
}

void WorkerThread::callTimer(js::Context* context, const Timer& timer)
{
    js::Value result = js::call(context, timer.callback, js::kUndefined, 0, nullptr);
    if (js::isException(result))
        report(context);
}

void WorkerThread::dispatchTask(js::Context* context, int kind, js::Value value)
{
    js::Value args[] = { js::newInt32(context, kind), value };
    if (js::isException(js::call(context, m_dispatcher, js::kUndefined, 2, args)))
        report(context);
}

void WorkerThread::trackRejection(js::Context* context, js::Value promise, js::Value reason, bool handled)
{
    auto& worker = *static_cast<WorkerThread*>(js::contextOpaque(context));
    if (handled) {
        for (usize index = 0; index < worker.m_rejections.size(); ++index) {
            const Rejection& rejection = worker.m_rejections[index];
            if (!rejection.handled && js::isSame(rejection.promise, promise)) {
                worker.m_rejections.remove(index);
                return;
            }
        }
    }
    if (worker.m_rejections.size() < 1024)
        worker.m_rejections.push({ promise, reason, handled });
}

void WorkerThread::reportRejections(js::Context* context)
{
    while (!m_rejections.isEmpty() && !closing()) {
        const auto rejections = move(m_rejections);
        m_rejections.clear();
        for (const Rejection& rejection : rejections) {
            const js::Value values[] { rejection.promise, rejection.reason, js::newBool(context, rejection.handled) };
            dispatchTask(context, 3, js::newArrayFrom(context, 3, values));
        }
        runJobs();
    }
}

void WorkerThread::runJobs()
{
    if (!closing())
        js::runMicrotasks(m_runtime);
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

js::Value WorkerThread::evaluateEntry(js::Context* context)
{
    const StringView text(m_source.data(), m_source.size() - 1);
    if (m_module)
        return js::evaluateCompiled(context, compileModule(context, StringView::fromCString(m_scriptName.data()), text));
    return js::evaluateCompiled(context, js::compile(context, text.data(), text.length(), m_scriptName.data(), js::CompileKind::Classic));
}

void WorkerThread::run()
{
    js::RuntimeOptions options;
    options.opaque = this;
    options.stackSize = kWorkerStack / 2;
    options.heapLimit = 24u << 20;
    options.worker = true;
    js::Runtime* runtime = js::newRuntime(options);
    js::setInterruptHandler(runtime, &WorkerThread::interrupted, this);
    js::setExhaustionHandler(runtime, [](void* opaque) { static_cast<WorkerThread*>(opaque)->m_exhausted = true; }, this);
    js::ModuleLoader loader;
    loader.normalize = &WorkerThread::normalizeModule;
    loader.load = &WorkerThread::loadModule;
    loader.import = &WorkerThread::importModule;
    loader.meta = [](js::Context* context, const char* name, js::Value meta) {
        js::defineValue(context, meta, "url", js::newString(context, name), js::kOpenProperty);
    };
    js::setModuleLoader(runtime, loader);
    js::setRejectionTracker(runtime, &WorkerThread::trackRejection);
    m_decoderClass = TextDecoderState::registerClass(runtime);
    m_compressionClass = CompressionState::registerClass(runtime);
    js::Context* context = js::newContext(runtime, this);
    if (!context) {
        constexpr char message[] = "\n0\n0\nWorker runtime could not be initialized";
        enqueue(reinterpret_cast<const u8*>(message), sizeof(message) - 1, MessageKind::Error);
        js::freeRuntime(runtime);
        return;
    }
    {
        platform::MutexLocker locker(m_mutex);
        m_runtime = runtime;
    }
    runContext(context);
    {
        platform::MutexLocker locker(m_mutex);
        m_runtime = nullptr;
    }
    m_indexedDB.release();
    m_timers.clear();
    m_dispatcher.reset();
    m_moduleImport.reset();
    m_reporter.reset();
    m_platform.reset();
    m_rejections.clear();
    m_modules.clear();
    js::freeContext(context);
    wasm::unregisterRuntimeClasses(runtime);
    js::freeRuntime(runtime);
}

void WorkerThread::runContext(js::Context* context)
{
    js::Scope entry(context);
    js::Value global = js::globalObject(context);
    js::Value host = js::newObject(context);
    for (int index = 0; index < static_cast<int>(sizeof(kNativeNames) / sizeof(kNativeNames[0])); ++index)
        js::setProperty(context, host, kNativeNames[index], js::newFunctionMagic(context, &WorkerThread::native, kNativeNames[index], 0, index));
    for (const char* name : kSharedKeyNames)
        js::setProperty(context, host, name, js::newPrivateSymbol(context, name));
    js::setProperty(context, global, "__mhWorkerNative", host);
    js::Value setup = evaluatePrelude(context);
    bool ready = !js::isException(setup);
    if (!ready)
        report(context);
    if (ready) {
        wasm::installWebAssembly(context);
        crypto::installWebCrypto(context, m_platform, m_secure);
        net::installRealtimeApis(context, nullptr, m_platform);
        const StringView key(m_storageKey.data(), m_storageKey.size());
        if (m_secure && key != "null")
            installCacheStorage(context, m_profile.data(), key, m_platform);
        m_platform.reset();
    }
    if (ready && !closing()) {
        js::Value result = evaluateEntry(context);
        if (js::isException(result) && m_module && !interrupted()) {
            js::takeException(context);
            enqueue(nullptr, 0, MessageKind::Failure);
            ready = false;
        } else if (js::isException(result)) {
            report(context);
            ready = !interrupted();
        } else if (m_module) {
            dispatchTask(context, 4, result);
        }
    }
    m_source = Vector<char>();
    runJobs();
    reportRejections(context);
    bool ranTimer = false;
    while (ready && !closing()) {
        waitWhilePaused();
        js::Scope iteration(context);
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
            if (timer.interval)
                m_timers[next].deadline = now + timer.interval;
            else
                m_timers.remove(next);
            callTimer(context, timer);
            runJobs();
            reportRejections(context);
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
        js::Value decoded = js::deserialize(context, message.bytes.data(), message.bytes.size());
        bool failed = js::isException(decoded);
        if (failed) {
            js::takeException(context);
            decoded = js::kUndefined;
        }
        const int kind = message.kind == MessageKind::Network ? 2 : failed ? 1 : 0;
        dispatchTask(context, kind, decoded);
        runJobs();
        reportRejections(context);
    }
}

}
