#include "net/event_loop.h"

#include "platform/clock.h"
#include "platform/socket.h"

#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

namespace mh::net {

namespace {

constexpr u32 kWaitForever = 0xffffffffu;
constexpr u64 kMaximumIOBudgetMicroseconds = 100000;
constexpr u64 kMaximumRefreshMeasurement = 5000000;

short pollEventsFor(Interest interest)
{
    short events = 0;
    if (static_cast<u8>(interest) & static_cast<u8>(Interest::Read))
        events |= POLLIN;
    if (static_cast<u8>(interest) & static_cast<u8>(Interest::Write))
        events |= POLLOUT;
    return events;
}

}

EventLoop::EventLoop() = default;

EventLoop::~EventLoop()
{
    if (m_wakeRead >= 0)
        close(m_wakeRead);
    if (m_wakeWrite >= 0)
        close(m_wakeWrite);
}

bool EventLoop::initialize()
{
    int descriptors[2];
    if (pipe(descriptors) != 0)
        return false;
    m_wakeRead = descriptors[0];
    m_wakeWrite = descriptors[1];
    platform::setNonBlocking(m_wakeRead);
    platform::setNonBlocking(m_wakeWrite);
    fcntl(m_wakeRead, F_SETFD, FD_CLOEXEC);
    fcntl(m_wakeWrite, F_SETFD, FD_CLOEXEC);
    m_now = platform::monotonicMilliseconds();
    m_pollSetDirty = true;
    return true;
}

void EventLoop::watch(int descriptor, Interest interest, IoHandler* handler)
{
    MH_CHECK(descriptor >= 0 && handler);
    for (Watch& existing : m_watches) {
        if (existing.descriptor == descriptor) {
            if (existing.interest != interest || existing.handler != handler) {
                existing.interest = interest;
                existing.handler = handler;
                m_pollSetDirty = true;
            }
            return;
        }
    }
    m_watches.push(Watch { descriptor, interest, handler });
    m_pollSetDirty = true;
}

void EventLoop::unwatch(int descriptor)
{
    for (usize index = 0; index < m_watches.size(); ++index) {
        if (m_watches[index].descriptor == descriptor) {
            m_watches.removeUnordered(index);
            m_pollSetDirty = true;
            return;
        }
    }
}

bool EventLoop::precedes(const Timer& first, const Timer& second)
{
    return first.deadline < second.deadline || (first.deadline == second.deadline && first.sequence < second.sequence);
}

TimerId EventLoop::enqueueTimer(TimerHeap& heap, u64 deadline, Task task, void* context)
{
    MH_CHECK(task);
    u32 id = registerTimer();
    heap.push(Timer { deadline, m_nextTimerSequence++, id, task, context });
    usize child = heap.size() - 1;
    while (child) {
        usize parent = (child - 1) / 2;
        if (!precedes(heap[child], heap[parent]))
            break;
        swap(heap[parent], heap[child]);
        child = parent;
    }
    return TimerId(id);
}

EventLoop::Timer EventLoop::popTimer(TimerHeap& heap)
{
    Timer top = heap[0];
    Timer last = heap.takeLast();
    usize size = heap.size();
    if (size) {
        heap[0] = last;
        usize parent = 0;
        while (true) {
            usize left = parent * 2 + 1;
            if (left >= size)
                break;
            usize smallest = left;
            if (left + 1 < size && precedes(heap[left + 1], heap[left]))
                smallest = left + 1;
            if (!precedes(heap[smallest], heap[parent]))
                break;
            swap(heap[parent], heap[smallest]);
            parent = smallest;
        }
    }
    return top;
}

u32 EventLoop::registerTimer()
{
    u32 id = m_nextTimerId++;
    if (!m_nextTimerId)
        m_nextTimerId = 1;
    m_liveTimers.set(id, true);
    return id;
}

TimerId EventLoop::scheduleIO(Task task, void* context, Delivery delivery)
{
    MH_CHECK(task);
    u32 id = registerTimer();
    IOQueue& queue = delivery == Delivery::DuringScript ? m_scriptIndependentIO : m_io;
    queue.ready.push(Timer { 0, 0, id, task, context });
    return TimerId(id);
}

TimerId EventLoop::scheduleCheckpoint(Task task, void* context)
{
    MH_CHECK(task);
    u32 id = registerTimer();
    m_checkpoints.push(Timer { 0, 0, id, task, context });
    return TimerId(id);
}

TimerId EventLoop::schedule(u32 delayMilliseconds, Task task, void* context)
{
    return enqueueTimer(m_timerHeap, platform::monotonicMilliseconds() + delayMilliseconds, task, context);
}

TimerId EventLoop::scheduleAt(u64 deadline, Task task, void* context)
{
    return enqueueTimer(m_timerHeap, deadline, task, context);
}

TimerId EventLoop::scheduleFrame(u64 deadline, Task task, void* context)
{
    return enqueueTimer(m_frameHeap, deadline, task, context);
}

u64 EventLoop::refreshTime()
{
    platform::MutexLocker locker(m_refreshMutex);
    const u64 now = platform::monotonicMicroseconds();
    if (now >= m_refreshOrigin) {
        const u64 refresh = now - (now - m_refreshOrigin) % m_refreshPeriod;
        if (refresh > m_refreshTime)
            m_refreshTime = refresh;
    }
    return m_refreshTime;
}

u64 EventLoop::nextRefresh(u32 delayMilliseconds)
{
    Task wanted = nullptr;
    void* context = nullptr;
    u64 refresh;
    {
        platform::MutexLocker locker(m_refreshMutex);
        u64 after = platform::monotonicMicroseconds() + static_cast<u64>(delayMilliseconds) * 1000;
        if (after < m_refreshTime + m_refreshPeriod / 2)
            after = m_refreshTime + m_refreshPeriod / 2;
        refresh = after < m_refreshOrigin ? m_refreshOrigin : after - (after - m_refreshOrigin) % m_refreshPeriod + m_refreshPeriod;
        m_refreshRequested = true;
        if (m_refreshWanted && !m_refreshTracked) {
            m_refreshTracked = true;
            wanted = m_refreshWanted;
            context = m_refreshContext;
        }
    }
    if (wanted)
        wanted(context);
    return (refresh + 999) / 1000;
}

void EventLoop::setRefreshSource(Task wanted, void* context)
{
    platform::MutexLocker locker(m_refreshMutex);
    m_refreshWanted = wanted;
    m_refreshContext = context;
    m_refreshTracked = false;
}

bool EventLoop::synchronizeRefresh(u64 refreshMicroseconds, u32 periodMicroseconds)
{
    MH_CHECK(periodMicroseconds);
    platform::MutexLocker locker(m_refreshMutex);
    u32 period = periodMicroseconds;
    const u64 elapsed = refreshMicroseconds > m_refreshOrigin ? refreshMicroseconds - m_refreshOrigin : 0;
    const u64 count = (elapsed + period / 2) / period;
    if (count && elapsed <= kMaximumRefreshMeasurement) {
        const u32 measured = static_cast<u32>((elapsed + count / 2) / count);
        if (measured >= period - period / 50 && measured <= period + period / 50)
            period = measured;
    }
    m_refreshPeriod = period;
    m_refreshOrigin = refreshMicroseconds;
    m_refreshTracked = m_refreshRequested;
    m_refreshRequested = false;
    return m_refreshTracked;
}

void EventLoop::cancel(TimerId timer)
{
    if (timer.isValid())
        m_liveTimers.remove(timer.value());
}

void EventLoop::post(Task task, void* context, Delivery delivery)
{
    MH_CHECK(task);
    bool needsWake;
    {
        platform::MutexLocker locker(m_postedMutex);
        (delivery == Delivery::DuringScript ? m_scriptIndependentPosted : m_posted).push(PostedTask { task, context });
        needsWake = !m_wakePending;
        m_wakePending = true;
    }
    if (needsWake) {
        u8 signal = 1;
        while (write(m_wakeWrite, &signal, 1) < 0 && errno == EINTR) {
        }
    }
}

void EventLoop::cancelPosted(Task task, void* context)
{
    platform::MutexLocker locker(m_postedMutex);
    Vector<PostedTask, Pool::Network>* const queues[] = { &m_posted, &m_scriptIndependentPosted };
    for (auto* queue : queues) {
        for (usize i = queue->size(); i > 0; --i) {
            const auto& entry = (*queue)[i - 1];
            if (entry.task == task && entry.context == context)
                queue->remove(i - 1);
        }
    }
    for (auto& entry : m_running) {
        if (entry.task == task && entry.context == context)
            entry = {};
    }
}

void EventLoop::stop()
{
    __atomic_store_n(&m_stopRequested, true, __ATOMIC_RELEASE);
    bool needsWake;
    {
        platform::MutexLocker locker(m_postedMutex);
        needsWake = !m_wakePending;
        m_wakePending = true;
    }
    if (needsWake) {
        u8 signal = 1;
        while (write(m_wakeWrite, &signal, 1) < 0 && errno == EINTR) {
        }
    }
}

void EventLoop::drainWakePipe()
{
    u8 buffer[64];
    while (true) {
        ssize_t got = read(m_wakeRead, buffer, sizeof(buffer));
        if (got > 0)
            continue;
        if (got < 0 && errno == EINTR)
            continue;
        break;
    }
}

bool EventLoop::hasPostedTasks()
{
    platform::MutexLocker locker(m_postedMutex);
    return !m_posted.isEmpty() || !m_scriptIndependentPosted.isEmpty();
}

void EventLoop::drainPostedTasks()
{
    {
        platform::MutexLocker locker(m_postedMutex);
        m_wakePending = false;
        if (m_posted.isEmpty())
            return;
        swap(m_posted, m_running);
    }
    for (const PostedTask& posted : m_running) {
        if (posted.task)
            posted.task(posted.context);
    }
    m_running.clear();
}

bool EventLoop::drainScriptIndependentTasks()
{
    Vector<PostedTask, Pool::Network> tasks;
    {
        platform::MutexLocker locker(m_postedMutex);
        if (m_scriptIndependentPosted.isEmpty())
            return false;
        swap(m_scriptIndependentPosted, tasks);
    }
    for (const PostedTask& posted : tasks)
        posted.task(posted.context);
    return true;
}

bool EventLoop::hasWorkDuringScript()
{
    if ((!m_runningFrames && !m_frameHeap.isEmpty()) || !m_scriptIndependentIO.isEmpty())
        return true;
    platform::MutexLocker locker(m_postedMutex);
    return !m_scriptIndependentPosted.isEmpty();
}

bool EventLoop::runDuringScript()
{
    bool ran = drainScriptIndependentTasks();
    ran |= runIO(m_scriptIndependentIO);
    ran |= runFrames(true);
    return ran;
}

bool EventLoop::runIO(IOQueue& queue)
{
    if (queue.running.isEmpty()) {
        if (queue.ready.isEmpty())
            return false;
        swap(queue.running, queue.ready);
    }
    bool ran = false;
    const u64 deadline = platform::monotonicMicroseconds() + 4000;
    while (queue.runningIndex < queue.running.size()) {
        const Timer job = queue.running[queue.runningIndex++];
        if (!m_liveTimers.remove(job.id))
            continue;
        job.task(job.context);
        ran = true;
        if (queue.runningIndex < queue.running.size() && platform::monotonicMicroseconds() >= deadline)
            return true;
    }
    queue.running.clear();
    queue.runningIndex = 0;
    return ran;
}

void EventLoop::runPendingIO()
{
    const u64 budget = m_timerRunMicroseconds < kMaximumIOBudgetMicroseconds ? m_timerRunMicroseconds : kMaximumIOBudgetMicroseconds;
    const u64 deadline = platform::monotonicMicroseconds() + budget;
    bool ran;
    do {
        ran = runIO(m_io);
        ran |= runIO(m_scriptIndependentIO);
        runFrames();
    } while (ran && (!m_io.isEmpty() || !m_scriptIndependentIO.isEmpty()) && platform::monotonicMicroseconds() < deadline);
}

bool EventLoop::runFrames(bool single)
{
    if (m_runningFrames || m_frameHeap.isEmpty())
        return false;
    m_runningFrames = true;
    bool ran = false;
    const u64 now = platform::monotonicMilliseconds();
    const u64 sequence = m_nextTimerSequence;
    while (!m_frameHeap.isEmpty() && m_frameHeap[0].deadline <= now && m_frameHeap[0].sequence < sequence) {
        const Timer frame = popTimer(m_frameHeap);
        if (!m_liveTimers.remove(frame.id))
            continue;
        frame.task(frame.context);
        ran = true;
        if (single || platform::monotonicMilliseconds() >= now + 4)
            break;
    }
    m_runningFrames = false;
    return ran;
}

void EventLoop::runDueTimers()
{
    while (!m_checkpoints.isEmpty()) {
        Timer checkpoint = m_checkpoints[0];
        m_checkpoints.remove(0);
        if (m_liveTimers.remove(checkpoint.id)) {
            checkpoint.task(checkpoint.context);
            if (!m_checkpoints.isEmpty())
                return;
        }
    }
    if (m_dueTimers.isEmpty()) {
        while (!m_timerHeap.isEmpty() && m_timerHeap[0].deadline <= m_now)
            m_dueTimers.push(popTimer(m_timerHeap));
    }
    constexpr u64 taskSliceMilliseconds = 8;
    u64 deadline = platform::monotonicMilliseconds() + taskSliceMilliseconds;
    while (m_dueTimerIndex < m_dueTimers.size()) {
        const Timer& due = m_dueTimers[m_dueTimerIndex++];
        if (m_liveTimers.remove(due.id))
            due.task(due.context);
        if (m_dueTimerIndex < m_dueTimers.size() && (!m_checkpoints.isEmpty() || platform::monotonicMilliseconds() >= deadline))
            return;
    }
    m_dueTimers.clear();
    m_dueTimerIndex = 0;
}

i32 EventLoop::pollTimeout(u32 maximumWaitMilliseconds) const
{
    if (!m_io.isEmpty() || !m_scriptIndependentIO.isEmpty() || !m_checkpoints.isEmpty() || m_dueTimerIndex < m_dueTimers.size())
        return 0;
    u64 wait = maximumWaitMilliseconds;
    auto includeDeadline = [&](const TimerHeap& heap) {
        if (heap.isEmpty())
            return;
        const u64 deadline = heap[0].deadline;
        const u64 remaining = deadline > m_now ? deadline - m_now : 0;
        if (remaining < wait)
            wait = remaining;
    };
    includeDeadline(m_timerHeap);
    includeDeadline(m_frameHeap);
    if (wait == kWaitForever)
        return -1;
    return wait > 0x7fffffffu ? 0x7fffffff : static_cast<i32>(wait);
}

void EventLoop::rebuildPollSet()
{
    m_pollSet.clear();
    m_pollSet.push(pollfd { m_wakeRead, POLLIN, 0 });
    for (const Watch& watch : m_watches) {
        short events = pollEventsFor(watch.interest);
        if (events)
            m_pollSet.push(pollfd { watch.descriptor, events, 0 });
    }
    m_pollSetDirty = false;
}

void EventLoop::runOnce(u32 maximumWaitMilliseconds)
{
    if (m_pollSetDirty)
        rebuildPollSet();
    m_now = platform::monotonicMilliseconds();
    int timeout = pollTimeout(maximumWaitMilliseconds);
    int ready = poll(m_pollSet.data(), static_cast<nfds_t>(m_pollSet.size()), timeout);
    m_now = platform::monotonicMilliseconds();

    if (ready > 0) {
        if (m_pollSet[0].revents)
            drainWakePipe();
        for (usize index = 1; index < m_pollSet.size(); ++index) {
            short revents = m_pollSet[index].revents;
            if (!revents)
                continue;
            int descriptor = m_pollSet[index].fd;
            IoHandler* handler = nullptr;
            for (const Watch& watch : m_watches) {
                if (watch.descriptor == descriptor) {
                    handler = watch.handler;
                    break;
                }
            }
            if (!handler)
                continue;
            bool failed = revents & (POLLERR | POLLNVAL);
            bool readable = revents & (POLLIN | POLLHUP);
            bool writable = revents & POLLOUT;
            handler->onIoReady(readable, writable, failed);
        }
    }

    drainPostedTasks();
    drainScriptIndependentTasks();
    runPendingIO();
    m_now = platform::monotonicMilliseconds();
    const u64 timersStart = platform::monotonicMicroseconds();
    runDueTimers();
    m_timerRunMicroseconds = platform::monotonicMicroseconds() - timersStart;
}

void EventLoop::run()
{
    while (!__atomic_load_n(&m_stopRequested, __ATOMIC_ACQUIRE))
        runOnce(kWaitForever);
    __atomic_store_n(&m_stopRequested, false, __ATOMIC_RELEASE);
}

}
