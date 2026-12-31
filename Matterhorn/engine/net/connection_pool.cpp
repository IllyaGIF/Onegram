#include "net/connection_pool.h"

#include "base/memory.h"

#include <poll.h>

namespace mh::net {

HttpConnection::~HttpConnection()
{
    if (m_http2) {
        destroyAt(m_http2);
        memory::deallocate(Pool::Network, m_http2, sizeof(Http2Session));
        m_http2 = nullptr;
    }
    if (m_tls) {
        destroyAt(m_tls);
        memory::deallocate(Pool::Network, m_tls, sizeof(TlsConnection));
        m_tls = nullptr;
    }
    m_socket.close();
}

HttpConnection* HttpConnection::create(StringView key)
{
    void* storage = memory::tryAllocate(Pool::Network, sizeof(HttpConnection));
    if (!storage)
        return nullptr;
    HttpConnection* connection = constructAt<HttpConnection>(storage);
    if (!key.isEmpty())
        connection->m_key.append(key.data(), key.length());
    return connection;
}

void HttpConnection::destroy(HttpConnection* connection)
{
    if (!connection)
        return;
    destroyAt(connection);
    memory::deallocate(Pool::Network, connection, sizeof(HttpConnection));
}

bool HttpConnection::startTls(TlsClientConfig& config, StringView hostname, StringView sessionKey, bool allowHttp2)
{
    MH_CHECK(!m_tls);
    void* storage = memory::tryAllocate(Pool::Network, sizeof(TlsConnection));
    if (!storage)
        return false;
    m_tls = constructAt<TlsConnection>(storage, config);
    return m_tls->begin(m_socket, hostname, sessionKey, allowHttp2);
}

bool HttpConnection::startHttp2(EventLoop& loop, Http2SessionObserver& observer, u8* readBuffer, usize readBufferSize)
{
    MH_CHECK(!m_http2);
    void* storage = memory::tryAllocate(Pool::Network, sizeof(Http2Session));
    if (!storage)
        return false;
    m_http2 = constructAt<Http2Session>(storage, loop, *this, observer, readBuffer, readBufferSize);
    return m_http2->start();
}

void HttpConnection::saveTlsSession()
{
    if (!m_tls || m_tlsSessionSaved)
        return;
    m_tlsSessionSaved = true;
    m_tls->saveSession(key());
}

platform::IoResult HttpConnection::write(const u8* data, usize length, bool& wantRead)
{
    wantRead = false;
    if (!m_tls)
        return m_socket.write(data, length);
    TlsIo io = m_tls->write(data, length);
    switch (io.status) {
    case TlsStatus::Done:
        return platform::IoResult { platform::IoStatus::Done, io.bytes, 0 };
    case TlsStatus::WantRead:
        wantRead = true;
        return platform::IoResult { platform::IoStatus::WouldBlock, 0, 0 };
    case TlsStatus::WantWrite:
        return platform::IoResult { platform::IoStatus::WouldBlock, 0, 0 };
    case TlsStatus::Closed:
        return platform::IoResult { platform::IoStatus::Closed, 0, 0 };
    case TlsStatus::Failed:
        break;
    }
    return platform::IoResult { platform::IoStatus::Failed, 0, m_tls->lastError() };
}

platform::IoResult HttpConnection::read(u8* buffer, usize capacity, bool& wantWrite)
{
    wantWrite = false;
    if (!m_tls)
        return m_socket.read(buffer, capacity);
    TlsIo io = m_tls->read(buffer, capacity);
    switch (io.status) {
    case TlsStatus::Done:
        return platform::IoResult { platform::IoStatus::Done, io.bytes, 0 };
    case TlsStatus::WantWrite:
        wantWrite = true;
        return platform::IoResult { platform::IoStatus::WouldBlock, 0, 0 };
    case TlsStatus::WantRead:
        return platform::IoResult { platform::IoStatus::WouldBlock, 0, 0 };
    case TlsStatus::Closed:
        return platform::IoResult { platform::IoStatus::Closed, 0, 0 };
    case TlsStatus::Failed:
        break;
    }
    return platform::IoResult { platform::IoStatus::Failed, 0, m_tls->lastError() };
}

bool HttpConnection::isUsable() const
{
    if (!m_socket.isOpen())
        return false;
    if (m_tls && m_tls->bufferedBytes())
        return false;
    pollfd entry { m_socket.descriptor(), POLLIN, 0 };
    int ready = poll(&entry, 1, 0);
    if (ready < 0)
        return false;
    return ready == 0;
}

ConnectionPool::ConnectionPool(EventLoop& loop)
    : m_loop(loop)
{
}

ConnectionPool::~ConnectionPool()
{
    closeAll();
    while (!m_sessions.isEmpty())
        destroySession(m_sessions.size() - 1);
    m_loop.cancel(m_pumpTimer);
    m_loop.cancel(m_reapTimer);
    m_loop.cancel(m_sweepTimer);
}

ConnectionPool::HostCount* ConnectionPool::hostCount(StringView key)
{
    for (HostCount& count : m_counts) {
        if (StringView(count.key.data(), count.key.size()) == key)
            return &count;
    }
    return nullptr;
}

const ConnectionPool::HostCount* ConnectionPool::hostCount(StringView key) const
{
    for (const HostCount& count : m_counts) {
        if (StringView(count.key.data(), count.key.size()) == key)
            return &count;
    }
    return nullptr;
}

ConnectionPool::OriginNote* ConnectionPool::originNote(StringView key, bool create)
{
    for (usize index = 0; index < m_origins.size(); ++index) {
        OriginNote& note = m_origins[index];
        if (StringView(note.key.data(), note.key.size()) != key)
            continue;
        if (index + 1 != m_origins.size()) {
            OriginNote moved = move(note);
            m_origins.remove(index);
            m_origins.push(move(moved));
        }
        return &m_origins.last();
    }
    if (!create)
        return nullptr;
    if (m_origins.size() >= kMaximumOrigins)
        m_origins.remove(0);
    OriginNote note { {}, false, false };
    note.key.append(key.data(), key.length());
    m_origins.push(move(note));
    return &m_origins.last();
}

const ConnectionPool::OriginNote* ConnectionPool::originNote(StringView key) const
{
    for (const OriginNote& note : m_origins) {
        if (StringView(note.key.data(), note.key.size()) == key)
            return &note;
    }
    return nullptr;
}

usize ConnectionPool::liveCount(StringView key) const
{
    const HostCount* count = hostCount(key);
    return count ? count->live : 0;
}

bool ConnectionPool::shouldAwaitPending(StringView key) const
{
    const OriginNote* note = originNote(key);
    if (!note || !note->http2 || note->http1Required)
        return false;
    const HostCount* count = hostCount(key);
    return count && count->pending > 0;
}

void ConnectionPool::requireHttp1(StringView key)
{
    originNote(key, true)->http1Required = true;
}

bool ConnectionPool::requiresHttp1(StringView key) const
{
    const OriginNote* note = originNote(key);
    return note && note->http1Required;
}

bool ConnectionPool::hasIdle(StringView key) const
{
    for (HttpConnection* connection : m_idle) {
        if (connection->key() == key)
            return true;
    }
    return false;
}

bool ConnectionPool::hasSession(StringView key) const
{
    if (requiresHttp1(key))
        return false;
    for (HttpConnection* connection : m_sessions) {
        if (connection->key() == key && connection->http2()->acceptsStreams())
            return true;
    }
    return false;
}

bool ConnectionPool::canCreate(StringView key) const
{
    if (liveCount(key) >= kMaximumPerHost)
        return false;
    if (m_live < kMaximumLive || !m_idle.isEmpty())
        return true;
    for (HttpConnection* connection : m_sessions) {
        if (connection->http2()->streamCount() == 0 && !connection->http2()->isBusy())
            return true;
    }
    return false;
}

bool ConnectionPool::waiterCanProceed(StringView key) const
{
    if (hasSession(key) || hasIdle(key))
        return true;
    return canCreate(key) && !shouldAwaitPending(key);
}

void ConnectionPool::closeAll()
{
    m_loop.cancel(m_sweepTimer);
    m_sweepTimer = TimerId();
    while (!m_idle.isEmpty())
        destroyConnection(m_idle.takeLast());
    for (usize index = m_sessions.size(); index > 0; --index) {
        Http2Session* session = m_sessions[index - 1]->http2();
        if (session->streamCount() == 0 && !session->isBusy()) {
            session->shutdown();
            destroySession(index - 1);
        }
    }
}

HttpConnection* ConnectionPool::findSession(StringView key)
{
    if (requiresHttp1(key))
        return nullptr;
    HttpConnection* best = nullptr;
    for (HttpConnection* connection : m_sessions) {
        if (connection->key() != key || !connection->http2()->acceptsStreams())
            continue;
        if (!best || connection->http2()->streamCount() < best->http2()->streamCount())
            best = connection;
    }
    if (best)
        best->markUsed();
    return best;
}

HttpConnection* ConnectionPool::takeIdle(StringView key)
{
    u64 now = m_loop.now();
    for (usize index = m_idle.size(); index > 0; --index) {
        HttpConnection* connection = m_idle[index - 1];
        if (connection->key() != key)
            continue;
        m_idle.remove(index - 1);
        if (now - connection->idleSince() < kIdleLifetime && connection->isUsable())
            return connection;
        destroyConnection(connection);
    }
    return nullptr;
}

HttpConnection* ConnectionPool::createConnection(StringView key)
{
    if (liveCount(key) >= kMaximumPerHost)
        return nullptr;
    if (m_live >= kMaximumLive && !evictOldest(StringView()) && !evictIdleSession())
        return nullptr;
    HttpConnection* connection = HttpConnection::create(key);
    if (!connection)
        return nullptr;
    ++m_live;
    HostCount* count = hostCount(key);
    if (count) {
        ++count->live;
        ++count->pending;
    } else {
        HostCount entry { {}, 1, 1 };
        entry.key.append(key.data(), key.length());
        m_counts.push(move(entry));
    }
    connection->m_pending = true;
    return connection;
}

void ConnectionPool::connectionEstablished(HttpConnection* connection)
{
    if (!connection->m_pending)
        return;
    connection->m_pending = false;
    HostCount* count = hostCount(connection->key());
    MH_CHECK(count && count->pending > 0);
    --count->pending;
    schedulePump();
}

bool ConnectionPool::adoptSession(HttpConnection* connection)
{
    connectionEstablished(connection);
    if (!m_sessionBuffer) {
        m_sessionBuffer = static_cast<u8*>(memory::tryAllocate(Pool::Network, kSessionReadBufferSize));
        if (!m_sessionBuffer) {
            destroyConnection(connection);
            return false;
        }
    }
    m_sessions.push(connection);
    originNote(connection->key(), true)->http2 = true;
    if (!connection->startHttp2(m_loop, *this, m_sessionBuffer, kSessionReadBufferSize)) {
        destroySession(m_sessions.size() - 1);
        return false;
    }
    schedulePump();
    return true;
}

void ConnectionPool::destroyConnection(HttpConnection* connection)
{
    if (!connection)
        return;
    HostCount* count = hostCount(connection->key());
    MH_CHECK(count && count->live > 0);
    if (connection->m_pending) {
        MH_CHECK(count->pending > 0);
        --count->pending;
    }
    if (--count->live == 0) {
        MH_CHECK(count->pending == 0);
        m_counts.removeUnordered(static_cast<usize>(count - m_counts.data()));
    }
    MH_CHECK(m_live > 0);
    --m_live;
    HttpConnection::destroy(connection);
    schedulePump();
}

void ConnectionPool::destroySession(usize index)
{
    HttpConnection* connection = m_sessions[index];
    MH_CHECK(!connection->http2() || !connection->http2()->isBusy());
    m_sessions.removeUnordered(index);
    destroyConnection(connection);
    if (m_sessions.isEmpty() && m_sessionBuffer) {
        memory::deallocate(Pool::Network, m_sessionBuffer, kSessionReadBufferSize);
        m_sessionBuffer = nullptr;
    }
}

bool ConnectionPool::evictOldest(StringView key)
{
    usize victim = m_idle.size();
    for (usize index = 0; index < m_idle.size(); ++index) {
        if (key.isEmpty() || m_idle[index]->key() == key) {
            if (victim == m_idle.size() || m_idle[index]->idleSince() < m_idle[victim]->idleSince())
                victim = index;
        }
    }
    if (victim == m_idle.size())
        return false;
    HttpConnection* connection = m_idle[victim];
    m_idle.remove(victim);
    destroyConnection(connection);
    return true;
}

bool ConnectionPool::evictIdleSession()
{
    usize victim = m_sessions.size();
    for (usize index = 0; index < m_sessions.size(); ++index) {
        Http2Session* session = m_sessions[index]->http2();
        if (session->streamCount() || session->isBusy())
            continue;
        if (victim == m_sessions.size() || session->idleSince() < m_sessions[victim]->http2()->idleSince())
            victim = index;
    }
    if (victim == m_sessions.size())
        return false;
    m_sessions[victim]->http2()->shutdown();
    destroySession(victim);
    return true;
}

void ConnectionPool::release(HttpConnection* connection)
{
    MH_CHECK(connection && !connection->http2());
    connectionEstablished(connection);
    if (!connection->isUsable()) {
        destroyConnection(connection);
        return;
    }
    if (m_idle.size() >= kMaximumIdle)
        evictOldest(StringView());
    connection->setIdleSince(m_loop.now());
    m_idle.push(connection);
    scheduleSweep();
    schedulePump();
}

void ConnectionPool::onSessionStateChanged(HttpConnection& connection)
{
    Http2Session* session = connection.http2();
    if (session->isClosed()) {
        scheduleReap();
        schedulePump();
        return;
    }
    if (session->streamCount() == 0)
        scheduleSweep();
    schedulePump();
}

void ConnectionPool::scheduleReap()
{
    if (m_reapTimer.isValid())
        return;
    m_reapTimer = m_loop.schedule(0, &reapSessions, this);
}

void ConnectionPool::reapSessions(void* opaque)
{
    ConnectionPool* self = static_cast<ConnectionPool*>(opaque);
    self->m_reapTimer = TimerId();
    for (usize index = self->m_sessions.size(); index > 0; --index) {
        Http2Session* session = self->m_sessions[index - 1]->http2();
        if (!session->isClosed())
            continue;
        if (session->isBusy()) {
            self->scheduleReap();
            continue;
        }
        self->destroySession(index - 1);
    }
}

void ConnectionPool::wait(StringView key, ConnectionWaiter* waiter, u8 urgency)
{
    Waiter entry { waiter, {}, urgency };
    entry.key.append(key.data(), key.length());
    m_waiters.push(move(entry));
    for (usize index = m_waiters.size() - 1; index && m_waiters[index - 1].urgency > urgency; --index)
        swap(m_waiters[index - 1], m_waiters[index]);
    schedulePump();
}

void ConnectionPool::cancelWait(ConnectionWaiter* waiter)
{
    for (usize index = 0; index < m_waiters.size(); ++index) {
        if (m_waiters[index].waiter == waiter) {
            m_waiters.remove(index);
            return;
        }
    }
}

void ConnectionPool::schedulePump()
{
    if (m_pumpTimer.isValid() || m_waiters.isEmpty())
        return;
    m_pumpTimer = m_loop.schedule(0, &pumpWaiters, this);
}

void ConnectionPool::pumpWaiters(void* opaque)
{
    ConnectionPool* self = static_cast<ConnectionPool*>(opaque);
    self->m_pumpTimer = TimerId();
    usize index = 0;
    while (index < self->m_waiters.size()) {
        StringView key(self->m_waiters[index].key.data(), self->m_waiters[index].key.size());
        if (!self->waiterCanProceed(key)) {
            ++index;
            continue;
        }
        ConnectionWaiter* waiter = self->m_waiters[index].waiter;
        self->m_waiters.remove(index);
        waiter->onConnectionSlotAvailable();
        index = 0;
    }
}

void ConnectionPool::scheduleSweep()
{
    if (m_sweepTimer.isValid() || (m_idle.isEmpty() && m_sessions.isEmpty()))
        return;
    m_sweepTimer = m_loop.schedule(kIdleLifetime / 4, &sweep, this);
}

void ConnectionPool::sweep(void* opaque)
{
    ConnectionPool* self = static_cast<ConnectionPool*>(opaque);
    self->m_sweepTimer = TimerId();
    u64 now = self->m_loop.now();
    for (usize index = self->m_idle.size(); index > 0; --index) {
        HttpConnection* connection = self->m_idle[index - 1];
        if (now - connection->idleSince() >= kIdleLifetime || !connection->isUsable()) {
            self->m_idle.remove(index - 1);
            self->destroyConnection(connection);
        }
    }
    for (usize index = self->m_sessions.size(); index > 0; --index) {
        Http2Session* session = self->m_sessions[index - 1]->http2();
        if (session->isBusy() || session->streamCount())
            continue;
        if (session->isClosed() || now - session->idleSince() >= kIdleLifetime) {
            session->shutdown();
            self->destroySession(index - 1);
        }
    }
    self->scheduleSweep();
}

}
