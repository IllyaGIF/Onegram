#pragma once

#include "base/string_view.h"
#include "base/vector.h"
#include "net/event_loop.h"
#include "net/http2_session.h"
#include "net/tls.h"
#include "platform/socket.h"

namespace mh::net {

class HttpConnection {
public:
    HttpConnection() = default;
    ~HttpConnection();

    HttpConnection(const HttpConnection&) = delete;
    HttpConnection& operator=(const HttpConnection&) = delete;

    static HttpConnection* create(StringView key);
    static void destroy(HttpConnection* connection);

    bool startTls(TlsClientConfig& config, StringView hostname, StringView sessionKey, bool allowHttp2);
    bool startHttp2(EventLoop& loop, Http2SessionObserver& observer, u8* readBuffer, usize readBufferSize);

    platform::IoResult write(const u8* data, usize length, bool& wantRead);
    platform::IoResult read(u8* buffer, usize capacity, bool& wantWrite);

    bool isUsable() const;
    void saveTlsSession();

    platform::TcpSocket& socket() { return m_socket; }
    TlsConnection* tls() { return m_tls; }
    Http2Session* http2() { return m_http2; }
    const Http2Session* http2() const { return m_http2; }
    StringView key() const { return StringView(m_key.data(), m_key.size()); }
    u64 idleSince() const { return m_idleSince; }
    void setIdleSince(u64 now) { m_idleSince = now; }
    u32 useCount() const { return m_useCount; }
    void markUsed() { ++m_useCount; }

private:
    friend class ConnectionPool;

    platform::TcpSocket m_socket;
    TlsConnection* m_tls { nullptr };
    Http2Session* m_http2 { nullptr };
    Vector<char, Pool::Network> m_key;
    u64 m_idleSince { 0 };
    u32 m_useCount { 0 };
    bool m_pending { false };
    bool m_tlsSessionSaved { false };
};

constexpr u8 kDefaultUrgency = 3;

class ConnectionWaiter {
public:
    virtual void onConnectionSlotAvailable() = 0;

protected:
    ~ConnectionWaiter() = default;
};

class ConnectionPool final : private Http2SessionObserver {
public:
    explicit ConnectionPool(EventLoop& loop);
    ~ConnectionPool();

    ConnectionPool(const ConnectionPool&) = delete;
    ConnectionPool& operator=(const ConnectionPool&) = delete;

    HttpConnection* findSession(StringView key);
    HttpConnection* takeIdle(StringView key);
    HttpConnection* createConnection(StringView key);
    void connectionEstablished(HttpConnection* connection);
    bool adoptSession(HttpConnection* connection);
    void release(HttpConnection* connection);
    void destroyConnection(HttpConnection* connection);
    void wait(StringView key, ConnectionWaiter* waiter, u8 urgency);
    void cancelWait(ConnectionWaiter* waiter);
    void closeAll();

    bool shouldAwaitPending(StringView key) const;
    void requireHttp1(StringView key);
    bool requiresHttp1(StringView key) const;

    usize idleCount() const { return m_idle.size(); }
    usize sessionCount() const { return m_sessions.size(); }
    usize liveCount() const { return m_live; }
    usize liveCount(StringView key) const;
    usize waitingCount() const { return m_waiters.size(); }

    static constexpr usize kMaximumPerHost = 6;
    static constexpr usize kMaximumLive = 16;
    static constexpr usize kMaximumIdle = 12;
    static constexpr usize kMaximumOrigins = 64;
    static constexpr u32 kIdleLifetime = 60000;
    static constexpr usize kSessionReadBufferSize = 16 * 1024;

private:
    struct HostCount {
        Vector<char, Pool::Network> key;
        usize live;
        usize pending;
    };

    struct Waiter {
        ConnectionWaiter* waiter;
        Vector<char, Pool::Network> key;
        u8 urgency;
    };

    struct OriginNote {
        Vector<char, Pool::Network> key;
        bool http2;
        bool http1Required;
    };

    void onSessionStateChanged(HttpConnection& connection) override;

    static void sweep(void* self);
    static void pumpWaiters(void* self);
    static void reapSessions(void* self);
    void scheduleSweep();
    void schedulePump();
    void scheduleReap();
    bool evictOldest(StringView key);
    bool evictIdleSession();
    void destroySession(usize index);
    HostCount* hostCount(StringView key);
    const HostCount* hostCount(StringView key) const;
    OriginNote* originNote(StringView key, bool create);
    const OriginNote* originNote(StringView key) const;
    bool hasIdle(StringView key) const;
    bool hasSession(StringView key) const;
    bool canCreate(StringView key) const;
    bool waiterCanProceed(StringView key) const;

    EventLoop& m_loop;
    Vector<HttpConnection*, Pool::Network> m_idle;
    Vector<HttpConnection*, Pool::Network> m_sessions;
    Vector<HostCount, Pool::Network> m_counts;
    Vector<Waiter, Pool::Network> m_waiters;
    Vector<OriginNote, Pool::Network> m_origins;
    u8* m_sessionBuffer { nullptr };
    usize m_live { 0 };
    TimerId m_sweepTimer;
    TimerId m_pumpTimer;
    TimerId m_reapTimer;
};

}
