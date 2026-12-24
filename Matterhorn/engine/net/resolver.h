#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/event_loop.h"
#include "platform/socket.h"
#include "platform/thread.h"

namespace mh::net {

struct ResolveResult {
    int error;
    Vector<platform::SocketAddress, Pool::Network> addresses;
};

using ResolveCallback = void (*)(void* context, ResolveResult& result);

class Resolver {
public:
    class Request;

    Resolver() = default;
    ~Resolver();

    Resolver(const Resolver&) = delete;
    Resolver& operator=(const Resolver&) = delete;

    bool start();
    void shutdown();

    Request* resolve(StringView host, u16 port, EventLoop& destination, ResolveCallback callback, void* context);
    void cancel(Request* request);

private:
    static void threadEntry(void* self);
    static void deliver(void* request);
    void workLoop();

    platform::Thread m_thread;
    platform::Mutex m_mutex;
    platform::ConditionVariable m_wake;
    Request* m_queueHead { nullptr };
    Request* m_queueTail { nullptr };
    bool m_shuttingDown { false };
};

}
