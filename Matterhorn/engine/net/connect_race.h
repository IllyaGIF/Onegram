#pragma once

#include "base/vector.h"
#include "net/event_loop.h"
#include "platform/socket.h"

namespace mh::net {

class ConnectRaceDelegate {
public:
    virtual void onConnectWon(platform::TcpSocket& socket) = 0;
    virtual void onConnectFailed(bool timedOut) = 0;

protected:
    ~ConnectRaceDelegate() = default;
};

class ConnectRace {
public:
    ConnectRace(EventLoop& loop, ConnectRaceDelegate& delegate);
    ~ConnectRace();

    ConnectRace(const ConnectRace&) = delete;
    ConnectRace& operator=(const ConnectRace&) = delete;

    void start(const Vector<platform::SocketAddress, Pool::Network>& addresses);
    void cancel();
    bool isRunning() const { return m_running; }
    usize attemptsStarted() const { return m_next; }

    static constexpr u32 kAttemptDelay = 250;
    static constexpr u32 kAttemptTimeout = 10000;
    static constexpr usize kMaximumParallel = 4;

private:
    struct Attempt final : IoHandler {
        ConnectRace* owner { nullptr };
        platform::TcpSocket socket;
        u64 startedAt { 0 };
        bool active { false };
        void onIoReady(bool readable, bool writable, bool failed) override;
    };

    static void delayElapsed(void* self);
    static void timeoutCheck(void* self);
    void startNextAttempt();
    void attemptReady(Attempt& attempt);
    void closeAttempt(Attempt& attempt);
    void failIfExhausted();
    void scheduleTimers();

    EventLoop& m_loop;
    ConnectRaceDelegate& m_delegate;
    Vector<platform::SocketAddress, Pool::Network> m_order;
    Attempt m_attempts[kMaximumParallel];
    usize m_next { 0 };
    TimerId m_delayTimer;
    TimerId m_timeoutTimer;
    bool m_running { false };
    bool m_sawTimeout { false };
};

}
