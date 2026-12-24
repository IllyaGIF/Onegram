#include "net/resolver.h"

#include "base/memory.h"

#include <netdb.h>
#include <stdio.h>
#include <string.h>

namespace mh::net {

class Resolver::Request {
public:
    Request* next { nullptr };
    EventLoop* destination { nullptr };
    ResolveCallback callback { nullptr };
    void* context { nullptr };
    ResolveResult result { 0, {} };
    bool cancelled { false };
    u16 port { 0 };
    u16 hostLength { 0 };
    char host[256] {};
};

namespace {

constexpr usize kResolverStackSize = 64 * 1024;

int resolveNow(const char* host, u16 port, ResolveResult& result)
{
    addrinfo hints;
    memset(&hints, 0, sizeof(hints));
    hints.ai_family = AF_UNSPEC;
    hints.ai_socktype = SOCK_STREAM;
    hints.ai_protocol = IPPROTO_TCP;
#if defined(AI_ADDRCONFIG)
    hints.ai_flags = AI_ADDRCONFIG;
#endif
    char service[8];
    snprintf(service, sizeof(service), "%u", static_cast<unsigned>(port));
    addrinfo* list = nullptr;
    int status = getaddrinfo(host, service, &hints, &list);
    if (status != 0)
        return status;
    for (addrinfo* entry = list; entry; entry = entry->ai_next) {
        platform::SocketAddress address;
        if (entry->ai_addr && platform::SocketAddress::fromSockaddr(entry->ai_addr, entry->ai_addrlen, address))
            result.addresses.push(address);
    }
    freeaddrinfo(list);
    return result.addresses.isEmpty() ? EAI_NONAME : 0;
}

}

Resolver::~Resolver()
{
    shutdown();
}

bool Resolver::start()
{
    return m_thread.start(&threadEntry, this, kResolverStackSize, "matterhorn.dns");
}

void Resolver::shutdown()
{
    if (!m_thread.isRunning())
        return;
    {
        platform::MutexLocker locker(m_mutex);
        m_shuttingDown = true;
        m_wake.signal();
    }
    m_thread.join();
    Request* pending = m_queueHead;
    while (pending) {
        Request* next = pending->next;
        destroyAt(pending);
        memory::deallocate(Pool::Network, pending, sizeof(Request));
        pending = next;
    }
    m_queueHead = nullptr;
    m_queueTail = nullptr;
}

Resolver::Request* Resolver::resolve(StringView host, u16 port, EventLoop& destination, ResolveCallback callback, void* context)
{
    MH_CHECK(callback);
    if (host.isEmpty() || host.length() >= sizeof(Request::host))
        return nullptr;
    Request* request = constructAt<Request>(memory::allocate(Pool::Network, sizeof(Request)));
    request->destination = &destination;
    request->callback = callback;
    request->context = context;
    request->port = port;
    request->hostLength = static_cast<u16>(host.length());
    memcpy(request->host, host.data(), host.length());
    request->host[host.length()] = '\0';
    platform::MutexLocker locker(m_mutex);
    if (m_queueTail)
        m_queueTail->next = request;
    else
        m_queueHead = request;
    m_queueTail = request;
    m_wake.signal();
    return request;
}

void Resolver::cancel(Request* request)
{
    if (request) {
        platform::MutexLocker locker(m_mutex);
        __atomic_store_n(&request->cancelled, true, __ATOMIC_RELEASE);
    }
}

void Resolver::threadEntry(void* self)
{
    static_cast<Resolver*>(self)->workLoop();
}

void Resolver::deliver(void* opaque)
{
    Request* request = static_cast<Request*>(opaque);
    if (!__atomic_load_n(&request->cancelled, __ATOMIC_ACQUIRE))
        request->callback(request->context, request->result);
    destroyAt(request);
    memory::deallocate(Pool::Network, request, sizeof(Request));
}

void Resolver::workLoop()
{
    while (true) {
        Request* request;
        {
            platform::MutexLocker locker(m_mutex);
            while (!m_queueHead && !m_shuttingDown)
                m_wake.wait(m_mutex);
            if (m_shuttingDown)
                return;
            request = m_queueHead;
            m_queueHead = request->next;
            if (!m_queueHead)
                m_queueTail = nullptr;
            request->next = nullptr;
        }
        if (!__atomic_load_n(&request->cancelled, __ATOMIC_ACQUIRE))
            request->result.error = resolveNow(request->host, request->port, request->result);
        {
            platform::MutexLocker locker(m_mutex);
            if (!__atomic_load_n(&request->cancelled, __ATOMIC_ACQUIRE)) {
                request->destination->post(&deliver, request);
                continue;
            }
        }
        destroyAt(request);
        memory::deallocate(Pool::Network, request, sizeof(Request));
    }
}

}
