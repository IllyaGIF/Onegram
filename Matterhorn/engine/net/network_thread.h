#pragma once

#include "net/http_transaction.h"
#include "net/websocket.h"
#include "platform/thread.h"

namespace mh::net {

class NetworkThread {
public:
    NetworkThread(Resolver& resolver, TlsClientConfig& tls);
    ~NetworkThread();

    NetworkThread(const NetworkThread&) = delete;
    NetworkThread& operator=(const NetworkThread&) = delete;

    bool start(StringView userAgent, StringView acceptLanguage);
    void stop();
    void closeConnections();

    ConnectionPool& connections() { return m_pool; }

    struct Job;
    struct Exchange;
    struct Channel;

private:
    friend class NetworkTransaction;
    friend class NetworkWebSocket;

    static void threadMain(void* opaque);
    static void shutdown(void* opaque);
    static void closeAll(void* opaque);
    static void startExchange(void* opaque);
    static void pauseExchange(void* opaque);
    static void resumeExchange(void* opaque);
    static void connectChannel(void* opaque);
    static void flushChannel(void* opaque);
    static void cancelJob(void* opaque);
    static void retireJob(void* opaque);

    void post(Task task, Job* job);
    void attach(Job* job);
    void cancel(Job* job);
    void retire(Job* job);

    EventLoop m_loop;
    ConnectionPool m_pool;
    NetworkContext m_context;
    platform::Thread m_thread;
    Job* m_live { nullptr };
    bool m_initialized { false };
    bool m_running { false };
};

class NetworkTransaction {
public:
    NetworkTransaction(NetworkContext& context, HttpClientDelegate& delegate);
    ~NetworkTransaction();

    NetworkTransaction(const NetworkTransaction&) = delete;
    NetworkTransaction& operator=(const NetworkTransaction&) = delete;

    bool start(const Url& url, HttpMethod method, const HttpRequestOptions& options = HttpRequestOptions());
    void cancel();
    void setReadPaused(bool paused);

    bool isActive() const { return m_active; }
    u64 requestStart() const { return m_requestStart; }
    bool wasReused() const { return m_reused; }
    HttpProtocol protocol() const { return m_protocol; }

    static constexpr usize kMaximumQueuedBytes = 512 * 1024;

private:
    friend struct NetworkThread::Exchange;

    static void deliverPosted(void* opaque);

    void deliver();
    void detach(bool cancelRemote);

    NetworkContext& m_context;
    HttpClientDelegate& m_delegate;
    NetworkThread::Exchange* m_exchange { nullptr };
    u64 m_requestStart { 0 };
    HttpProtocol m_protocol { HttpProtocol::None };
    bool m_reused { false };
    bool m_active { false };
    bool m_readPaused { false };
};

class NetworkWebSocket {
public:
    NetworkWebSocket(NetworkContext& network, WebSocketDelegate& delegate);
    ~NetworkWebSocket();

    NetworkWebSocket(const NetworkWebSocket&) = delete;
    NetworkWebSocket& operator=(const NetworkWebSocket&) = delete;

    bool connect(const Url& url, StringView origin, StringView protocols);
    bool send(const u8* data, usize length, bool isBinary);
    void close(u16 code, StringView reason);
    void abort();

    usize bufferedAmount() const { return m_buffered; }

private:
    friend struct NetworkThread::Channel;

    enum class Phase : u8 {
        Idle,
        Connecting,
        Open,
        Closing,
        Closed,
    };

    static void deliverPosted(void* opaque);

    void deliver();
    void detach(bool abortRemote);
    void fail();

    NetworkContext& m_network;
    WebSocketDelegate& m_delegate;
    NetworkThread::Channel* m_channel { nullptr };
    usize m_buffered { 0 };
    Phase m_phase { Phase::Idle };
};

}
