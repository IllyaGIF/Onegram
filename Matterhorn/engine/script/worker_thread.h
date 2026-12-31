#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "platform/thread.h"
#include "net/url.h"

#include "js/js.h"
#include "script/idb_store.h"
#include "script/intl_data.h"

namespace mh::script {

class WorkerThread {
public:
    enum class MessageKind : u8 {
        Data,
        Error,
        Failure,
        Network,
        ImportScripts,
        ImportModule,
        ImportJson,
    };

    struct Message {
        Vector<u8, Pool::Script> bytes;
        MessageKind kind { MessageKind::Data };
    };

    struct Source {
        Vector<char> address;
        Vector<char> text;
        bool loaded { false };
    };

    WorkerThread() = default;
    ~WorkerThread();

    bool start(const net::Url& location, const net::Url& origin, Vector<u8, Pool::Script>&& navigator, Vector<char>&& source, Vector<char>&& name, const char* profile, Vector<char, Pool::Network>&& storageKey, bool module, bool secure);
    bool post(const u8* bytes, usize size, MessageKind kind);
    void provide(Vector<Source, Pool::Script>&& sources);
    void setPaused(bool paused);
    void stop();
    int notification() const { return m_read; }
    void drain(Vector<Message, Pool::Script>& messages, bool& finished);

    static constexpr usize maximumMessage = 32u << 20;
    static constexpr usize maximumQueued = 48u << 20;
    static constexpr usize maximumMessages = 16384;

private:
    struct Rejection {
        js::Global promise;
        js::Global reason;
        bool handled;
    };

    struct Timer {
        js::Global callback;
        u64 deadline;
        u32 id;
        u32 interval;
    };

    struct Module {
        Vector<char> address;
        js::Global code;
    };

    static void run(void* opaque);
    static char* normalizeModule(js::Context* context, const char* base, const char* name, js::Value attributes);
    static js::Value loadModule(js::Context* context, const char* name);
    static js::Value importModule(js::Context* context, const char* base, const char* name, js::Value attributes);
    static int interrupted(js::Runtime*, void* opaque);
    static js::Value native(js::Context* context, js::Value, int count, js::Value* args, int operation);

    void run();
    void runContext(js::Context* context);
    js::Value evaluateEntry(js::Context* context);
    js::Value importScripts(js::Context* context, js::Value addresses);
    js::Value waitNetwork(js::Context* context);
    void reportError(js::Context* context, js::Value error);
    static void trackRejection(js::Context* context, js::Value promise, js::Value reason, bool handled);
    void reportRejections(js::Context* context);
    void dispatchTask(js::Context* context, int kind, js::Value value);
    js::Value compileModule(js::Context* context, StringView address, StringView text);
    bool requestSources(const Vector<char>& addresses, MessageKind kind, Vector<Source, Pool::Script>& sources);
    void notify();
    bool enqueue(const u8* bytes, usize length, MessageKind kind);
    void report(js::Context* context);
    void callTimer(js::Context* context, const Timer& timer);
    void runJobs();
    void waitWhilePaused();
    bool interrupted() const { return __atomic_load_n(&m_stop, __ATOMIC_ACQUIRE); }
    bool closing() const { return m_exhausted || interrupted() || __atomic_load_n(&m_selfClosing, __ATOMIC_ACQUIRE); }

    platform::Thread m_thread;
    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;
    net::Url m_location;
    Vector<char> m_scriptName;
    Vector<char, Pool::Network> m_origin;
    Vector<char> m_profile;
    Vector<char, Pool::Network> m_storageKey;
    IndexedDBAccess m_indexedDB;
    Vector<u8, Pool::Script> m_navigator;
    Vector<char> m_source;
    Vector<char> m_name;
    Vector<Message, Pool::Script> m_incoming;
    Vector<Message, Pool::Script> m_outgoing;
    usize m_incomingBytes { 0 };
    usize m_outgoingBytes { 0 };
    Vector<Timer, Pool::Script> m_timers;
    js::Runtime* m_runtime { nullptr };
    js::ClassId m_decoderClass { 0 };
    js::ClassId m_compressionClass { 0 };
    js::Global m_dispatcher;
    js::Global m_moduleImport;
    js::Global m_reporter;
    js::Global m_platform;
    Vector<Rejection, Pool::Script> m_rejections;
    Vector<Module, Pool::Script> m_modules;
    Vector<Source, Pool::Script> m_provided;
    bool m_hasProvided { false };
    u32 m_nextTimer { 1 };
    int m_read { -1 };
    int m_write { -1 };
    bool m_module { false };
    bool m_secure { false };
    bool m_stop { false };
    bool m_paused { false };
    bool m_selfClosing { false };
    bool m_finished { false };
    bool m_exhausted { false };
    IntlCache m_intl;
};

}
