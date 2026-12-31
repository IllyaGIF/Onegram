#pragma once

#include "base/hash_map.h"
#include "base/vector.h"
#include "platform/thread.h"

#include <poll.h>

namespace mh::net {

class IoHandler {
public:
    virtual void onIoReady(bool readable, bool writable, bool failed) = 0;

protected:
    ~IoHandler() = default;
};

using Task = void (*)(void* context);

enum class Delivery : u8 {
    BetweenScripts,
    DuringScript,
};

class TimerId {
public:
    constexpr TimerId() = default;
    constexpr explicit TimerId(u32 value)
        : m_value(value)
    {
    }

    constexpr u32 value() const { return m_value; }
    constexpr bool isValid() const { return m_value != 0; }

private:
    u32 m_value { 0 };
};

enum class Interest : u8 {
    None = 0,
    Read = 1,
    Write = 2,
    ReadWrite = 3,
};

class EventLoop {
public:
    EventLoop();
    ~EventLoop();

    EventLoop(const EventLoop&) = delete;
    EventLoop& operator=(const EventLoop&) = delete;

    bool initialize();

    void watch(int descriptor, Interest interest, IoHandler* handler);
    void unwatch(int descriptor);

    TimerId schedule(u32 delayMilliseconds, Task task, void* context);
    TimerId scheduleAt(u64 deadline, Task task, void* context);
    TimerId scheduleFrame(u64 deadline, Task task, void* context);
    TimerId scheduleIO(Task task, void* context, Delivery delivery = Delivery::BetweenScripts);
    TimerId scheduleCheckpoint(Task task, void* context);
    void cancel(TimerId timer);

    void post(Task task, void* context, Delivery delivery = Delivery::BetweenScripts);
    void cancelPosted(Task task, void* context);
    bool hasPostedTasks();
    void stop();

    void run();
    void runOnce(u32 maximumWaitMilliseconds);
    bool hasWorkDuringScript();
    bool runDuringScript();

    u64 now() const { return m_now; }

    u64 refreshTime();
    u64 nextRefresh(u32 delayMilliseconds = 0);
    void setRefreshSource(Task wanted, void* context);
    bool synchronizeRefresh(u64 refreshMicroseconds, u32 periodMicroseconds);

private:
    static constexpr u32 kDefaultRefreshPeriod = 16667;

    struct Watch {
        int descriptor;
        Interest interest;
        IoHandler* handler;
    };

    struct Timer {
        u64 deadline;
        u64 sequence;
        u32 id;
        Task task;
        void* context;
    };

    struct PostedTask {
        Task task;
        void* context;
    };

    static bool precedes(const Timer& first, const Timer& second);
    u32 registerTimer();
    using TimerHeap = Vector<Timer, Pool::Network>;
    TimerId enqueueTimer(TimerHeap& heap, u64 deadline, Task task, void* context);
    static Timer popTimer(TimerHeap& heap);
    bool runFrames(bool single = false);
    struct IOQueue {
        Vector<Timer, Pool::Network> ready;
        Vector<Timer, Pool::Network> running;
        usize runningIndex { 0 };

        bool isEmpty() const { return ready.isEmpty() && running.isEmpty(); }
    };
    bool runIO(IOQueue& queue);
    void runPendingIO();
    void runDueTimers();
    void drainPostedTasks();
    bool drainScriptIndependentTasks();
    void drainWakePipe();
    i32 pollTimeout(u32 maximumWaitMilliseconds) const;
    void rebuildPollSet();

    Vector<Watch, Pool::Network> m_watches;
    Vector<pollfd, Pool::Network> m_pollSet;
    bool m_pollSetDirty { true };

    IOQueue m_io;
    IOQueue m_scriptIndependentIO;
    u64 m_timerRunMicroseconds { 0 };
    TimerHeap m_timerHeap;
    TimerHeap m_frameHeap;
    bool m_runningFrames { false };
    Vector<Timer, Pool::Network> m_checkpoints;
    Vector<Timer, Pool::Network> m_dueTimers;
    usize m_dueTimerIndex { 0 };
    HashMap<u32, bool, DefaultHash<u32>, Pool::Network> m_liveTimers;
    u32 m_nextTimerId { 1 };
    u64 m_nextTimerSequence { 0 };

    platform::Mutex m_postedMutex;
    Vector<PostedTask, Pool::Network> m_posted;
    Vector<PostedTask, Pool::Network> m_running;
    Vector<PostedTask, Pool::Network> m_scriptIndependentPosted;
    bool m_wakePending { false };
    bool m_stopRequested { false };

    platform::Mutex m_refreshMutex;
    u64 m_refreshOrigin { 0 };
    u32 m_refreshPeriod { kDefaultRefreshPeriod };
    u64 m_refreshTime { 0 };
    Task m_refreshWanted { nullptr };
    void* m_refreshContext { nullptr };
    bool m_refreshRequested { false };
    bool m_refreshTracked { false };

    int m_wakeRead { -1 };
    int m_wakeWrite { -1 };
    u64 m_now { 0 };
};

}
