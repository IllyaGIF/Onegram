#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "platform/thread.h"
#include "net/url.h"

#include <quickjs.h>

namespace mh::script {

class WorkerThread {
public:
    enum class MessageKind : u8 {
        Data,
        Error,
        Fetch,
    };

    struct Message {
        Vector<u8, Pool::Script> bytes;
        MessageKind kind { MessageKind::Data };
    };

    WorkerThread() = default;
    ~WorkerThread();

    bool start(const net::Url& location, const net::Url& origin, Vector<u8, Pool::Script>&& navigator, Vector<char>&& source, Vector<char>&& name, bool module);
    bool post(const u8* bytes, usize size, MessageKind kind);
    void stop();
    int notification() const { return m_read; }
    void drain(Vector<Message, Pool::Script>& messages, bool& finished);

    static constexpr usize maximumMessage = 1u << 20;

private:
    struct Timer {
        JSValue callback;
        JSValue arguments;
        u64 deadline;
        u32 id;
        u32 interval;
    };

    static void run(void* opaque);
    static int interrupted(JSRuntime*, void* opaque);
    static JSValue native(JSContext* context, JSValueConst, int count, JSValueConst* args, int operation);

    void run();
    JSValue evaluateEntry(JSContext* context);
    void notify();
    bool enqueue(const u8* bytes, usize length, MessageKind kind);
    void report(JSContext* context);
    void releaseTimer(JSContext* context, const Timer& timer);
    void callTimer(JSContext* context, const Timer& timer);
    void runJobs(JSContext* context);
    bool interrupted() const { return __atomic_load_n(&m_stop, __ATOMIC_ACQUIRE); }
    bool closing() const { return interrupted() || __atomic_load_n(&m_selfClosing, __ATOMIC_ACQUIRE); }

    platform::Thread m_thread;
    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;
    net::Url m_location;
    Vector<char> m_scriptName;
    Vector<char, Pool::Network> m_origin;
    Vector<u8, Pool::Script> m_navigator;
    Vector<char> m_source;
    Vector<char> m_name;
    Vector<Message, Pool::Script> m_incoming;
    Vector<Message, Pool::Script> m_outgoing;
    usize m_incomingBytes { 0 };
    usize m_outgoingBytes { 0 };
    Vector<Timer, Pool::Script> m_timers;
    JSClassID m_platformClass { 0 };
    JSValue m_dispatcher { JS_UNDEFINED };
    u32 m_nextTimer { 1 };
    int m_read { -1 };
    int m_write { -1 };
    bool m_module { false };
    bool m_stop { false };
    bool m_selfClosing { false };
    bool m_finished { false };
};

}
