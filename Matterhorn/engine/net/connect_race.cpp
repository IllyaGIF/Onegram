#include "net/connect_race.h"

namespace mh::net {

ConnectRace::ConnectRace(EventLoop& loop, ConnectRaceDelegate& delegate)
    : m_loop(loop)
    , m_delegate(delegate)
{
    for (Attempt& attempt : m_attempts)
        attempt.owner = this;
}

ConnectRace::~ConnectRace()
{
    cancel();
}

void ConnectRace::start(const Vector<platform::SocketAddress, Pool::Network>& addresses)
{
    cancel();
    m_order.clear();
    m_next = 0;
    m_sawTimeout = false;
    bool preferIpv6 = !addresses.isEmpty() && addresses[0].isIpv6();
    usize firstIndex = 0;
    usize secondIndex = 0;
    while (true) {
        bool added = false;
        while (firstIndex < addresses.size() && addresses[firstIndex].isIpv6() != preferIpv6)
            ++firstIndex;
        if (firstIndex < addresses.size()) {
            m_order.push(addresses[firstIndex++]);
            added = true;
        }
        while (secondIndex < addresses.size() && addresses[secondIndex].isIpv6() == preferIpv6)
            ++secondIndex;
        if (secondIndex < addresses.size()) {
            m_order.push(addresses[secondIndex++]);
            added = true;
        }
        if (!added)
            break;
    }
    m_running = true;
    startNextAttempt();
}

void ConnectRace::cancel()
{
    m_loop.cancel(m_delayTimer);
    m_loop.cancel(m_timeoutTimer);
    m_delayTimer = TimerId();
    m_timeoutTimer = TimerId();
    for (Attempt& attempt : m_attempts)
        closeAttempt(attempt);
    m_running = false;
}

void ConnectRace::closeAttempt(Attempt& attempt)
{
    if (!attempt.active)
        return;
    m_loop.unwatch(attempt.socket.descriptor());
    attempt.socket.close();
    attempt.active = false;
}

void ConnectRace::scheduleTimers()
{
    m_loop.cancel(m_delayTimer);
    m_delayTimer = TimerId();
    if (m_next < m_order.size())
        m_delayTimer = m_loop.schedule(kAttemptDelay, &delayElapsed, this);
    if (!m_timeoutTimer.isValid())
        m_timeoutTimer = m_loop.schedule(kAttemptTimeout / 4, &timeoutCheck, this);
}

void ConnectRace::startNextAttempt()
{
    while (m_running && m_next < m_order.size()) {
        Attempt* slot = nullptr;
        for (Attempt& attempt : m_attempts) {
            if (!attempt.active) {
                slot = &attempt;
                break;
            }
        }
        if (!slot)
            break;
        const platform::SocketAddress& address = m_order[m_next++];
        if (slot->socket.beginConnect(address) != 0)
            continue;
        slot->active = true;
        slot->startedAt = m_loop.now();
        m_loop.watch(slot->socket.descriptor(), Interest::Write, slot);
        scheduleTimers();
        return;
    }
    failIfExhausted();
}

void ConnectRace::failIfExhausted()
{
    if (!m_running)
        return;
    for (const Attempt& attempt : m_attempts) {
        if (attempt.active)
            return;
    }
    if (m_next < m_order.size())
        return;
    bool timedOut = m_sawTimeout;
    cancel();
    m_delegate.onConnectFailed(timedOut);
}

void ConnectRace::delayElapsed(void* opaque)
{
    ConnectRace* self = static_cast<ConnectRace*>(opaque);
    self->m_delayTimer = TimerId();
    self->startNextAttempt();
}

void ConnectRace::timeoutCheck(void* opaque)
{
    ConnectRace* self = static_cast<ConnectRace*>(opaque);
    self->m_timeoutTimer = TimerId();
    u64 now = self->m_loop.now();
    bool closedAny = false;
    for (Attempt& attempt : self->m_attempts) {
        if (attempt.active && now - attempt.startedAt >= kAttemptTimeout) {
            self->closeAttempt(attempt);
            self->m_sawTimeout = true;
            closedAny = true;
        }
    }
    if (closedAny) {
        self->startNextAttempt();
        if (!self->m_running)
            return;
    }
    for (const Attempt& attempt : self->m_attempts) {
        if (attempt.active) {
            self->m_timeoutTimer = self->m_loop.schedule(kAttemptTimeout / 4, &timeoutCheck, self);
            return;
        }
    }
}

void ConnectRace::Attempt::onIoReady(bool readable, bool writable, bool failed)
{
    if (!active || (!readable && !writable && !failed))
        return;
    owner->attemptReady(*this);
}

void ConnectRace::attemptReady(Attempt& attempt)
{
    if (attempt.socket.finishConnect() != 0) {
        closeAttempt(attempt);
        startNextAttempt();
        return;
    }
    m_loop.unwatch(attempt.socket.descriptor());
    attempt.active = false;
    platform::TcpSocket winner = move(attempt.socket);
    cancel();
    m_delegate.onConnectWon(winner);
}

}
