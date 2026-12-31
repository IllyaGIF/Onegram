#include "webgl/device.h"

#include "webgl/webgl.h"
#include "base/memory.h"
#include "base/utility.h"
#include "platform/clock.h"

namespace mh::webgl {

namespace {

constexpr usize kStackSize = sizeof(void*) == 8 ? 8u << 20 : 4u << 20;
constexpr usize kQueuedBytesLimit = 16u << 20;
constexpr u32 kQueuedTaskLimit = 16;
constexpr u32 kDrawingCheckInterval = 1;
constexpr u32 kLongestPart = 100000;
constexpr u32 kMaximumContexts = sizeof(void*) == 8 ? 16 : 4;

u32 smoothed(u32 average, u32 sample)
{
    return average ? (average * 3 + sample) / 4 : sample;
}

u32 elapsedPart(u64 began)
{
    return static_cast<u32>(min<u64>(platform::monotonicMicroseconds() - began, kLongestPart));
}

usize sizeOf(const Task& task)
{
    usize bytes = task.words.size() * sizeof(u32);
    for (const Payload& payload : task.payloads)
        bytes += payload.size;
    return bytes;
}

}

class Device {
public:
    static Device& shared();

    bool enqueue(Channel& channel, Task&& task, bool wait);
    void paceFrames();
    void request(Channel& channel, Task::Kind kind);
    void suspend();
    void resume();
    void loseIdleChannels();

private:
    struct Entry {
        Ref<Channel> channel;
        Task task;
        Entry* next { nullptr };
    };

    static void run(void* self) { static_cast<Device*>(self)->loop(); }
    void loop();
    void park();
    void track(Channel& channel, Task::Kind kind);
    void execute(Channel& channel, Task& task);
    void append(Channel& channel, Task&& task);
    void discard(Channel& channel);
    u32 activeContexts() const;
    bool loseOldestContext();
    bool initialize(Channel& channel, const Task& task);
    void finish(Channel& channel);
    void present(Channel& channel, Task& task);
    bool checkDrawing();
    void endDrawing();

    platform::Mutex m_mutex;
    platform::ConditionVariable m_work;
    platform::ConditionVariable m_done;
    platform::Thread m_thread;
    Entry* m_first { nullptr };
    Entry* m_last { nullptr };
    Channel* m_running { nullptr };
    Channel* m_current { nullptr };
    u32 m_useClock { 0 };
    Vector<Channel*, Pool::Script> m_live;
    bool m_started { false };
    bool m_suspended { false };
    bool m_parked { false };
    u32 m_framesQueued { 0 };
    u32 m_framesIssued { 0 };
    u32 m_framesDrawn { 0 };
    u32 m_roundEnd { 0 };
    u32 m_drawingPart { 0 };
    u32 m_preparingPart { 0 };
    u64 m_scriptResumed { 0 };
    u64 m_frameBegan { 0 };
    u64 m_drawingBegan { 0 };
    u64 m_drawingEnded { 0 };
    Channel* m_drawingChannel { nullptr };
};

Device& Device::shared()
{
    static Device* const device = constructAt<Device>(memory::allocate(Pool::Script, sizeof(Device)));
    return *device;
}

void Device::append(Channel& channel, Task&& task)
{
    channel.m_queuedBytes += sizeOf(task);
    ++channel.m_submitted;
    m_framesQueued += task.frame != 0;
    auto* const entry = constructAt<Entry>(memory::allocate(Pool::Script, sizeof(Entry)));
    entry->channel = Ref<Channel>::retain(&channel);
    entry->task = move(task);
    if (m_last)
        m_last->next = entry;
    else
        m_first = entry;
    m_last = entry;
    m_work.signal();
}

void Device::discard(Channel& channel)
{
    Entry** link = &m_first;
    m_last = nullptr;
    while (Entry* const entry = *link) {
        if (entry->channel.get() != &channel) {
            m_last = entry;
            link = &entry->next;
            continue;
        }
        *link = entry->next;
        channel.m_queuedBytes -= sizeOf(entry->task);
        ++channel.m_completed;
        if (entry->task.frame) {
            ++m_framesIssued;
            if (!m_drawingChannel)
                m_framesDrawn = m_framesIssued;
            channel.m_frames->publish(entry->task.frame, 0, 0, {});
        }
        if (entry->task.kind == Task::Kind::Deliver)
            channel.m_frames->deliver(0, 0, {});
        destroyAt(entry);
        memory::deallocate(Pool::Script, entry, sizeof(Entry));
    }
}

bool Device::enqueue(Channel& channel, Task&& task, bool wait)
{
    platform::MutexLocker locker(m_mutex);
    if (!m_started) {
        if (!m_thread.start(&Device::run, this, kStackSize, "webgl"))
            return false;
        m_started = true;
    }
    const auto isFull = [&] { return channel.m_queuedBytes > kQueuedBytesLimit || channel.m_submitted - channel.m_completed >= kQueuedTaskLimit; };
    while (!m_suspended && isFull())
        m_done.wait(m_mutex);
    const Task::Kind kind = task.kind;
    if (m_suspended && kind != Task::Kind::Destroy) {
        if (kind == Task::Kind::Create || kind == Task::Kind::Restore)
            return false;
        if (wait || isFull()) {
            if (task.frame)
                channel.m_frames->publish(task.frame, 0, 0, {});
            finish(channel);
            return false;
        }
    }
    append(channel, move(task));
    if (!wait)
        return true;
    const u32 ticket = channel.m_submitted;
    while (static_cast<i32>(channel.m_completed - ticket) < 0) {
        if (m_suspended && m_running != &channel) {
            finish(channel);
            return false;
        }
        m_done.wait(m_mutex);
    }
    return true;
}

void Device::finish(Channel& channel)
{
    discard(channel);
    __atomic_store_n(&channel.m_lost, true, __ATOMIC_RELEASE);
    Task task;
    task.kind = Task::Kind::Lose;
    append(channel, move(task));
}

void Device::paceFrames()
{
    platform::MutexLocker locker(m_mutex);
    const auto isDrawn = [&](u32 frame) { return static_cast<i32>(m_framesDrawn - frame) >= 0; };
    const u32 previous = m_roundEnd, current = m_framesQueued;
    while (!m_suspended && !isDrawn(previous))
        m_done.wait(m_mutex);
    m_roundEnd = current;
    while (!m_suspended && !isDrawn(current)) {
        const u64 now = platform::monotonicMicroseconds();
        const u64 began = m_drawingChannel ? m_drawingBegan : m_frameBegan ? m_frameBegan : now;
        const u64 ends = max(began, m_drawingEnded) + m_drawingPart;
        const u64 ready = now + m_preparingPart + m_drawingPart / 2;
        if (ready >= ends)
            break;
        m_done.waitFor(m_mutex, static_cast<u32>((ends - ready) / 1000) + 1);
    }
    m_scriptResumed = platform::monotonicMicroseconds();
}

bool Device::checkDrawing()
{
    if (!m_drawingChannel)
        return false;
    LiveOutput& output = m_drawingChannel->m_renderer->output();
    m_mutex.unlock();
    const bool drawn = output.hasDrawn();
    m_mutex.lock();
    if (drawn)
        endDrawing();
    return !drawn;
}

void Device::endDrawing()
{
    if (!m_drawingChannel)
        return;
    const u64 previous = m_drawingEnded;
    m_drawingEnded = platform::monotonicMicroseconds();
    m_drawingPart = smoothed(m_drawingPart, elapsedPart(max(previous, m_drawingBegan)));
    m_drawingChannel = nullptr;
    m_framesDrawn = m_framesIssued;
    m_done.broadcast();
}

void Device::present(Channel& channel, Task& task)
{
    LiveOutput& output = channel.m_renderer->output();
    {
        platform::MutexLocker locker(m_mutex);
        if (m_scriptResumed)
            m_preparingPart = smoothed(m_preparingPart, elapsedPart(m_scriptResumed));
    }
    if (output.isDrawing()) {
        glFlush();
        output.waitUntilDrawn();
        platform::MutexLocker locker(m_mutex);
        endDrawing();
    }
    channel.m_renderer->present(task.frame, task.surface);
    platform::MutexLocker locker(m_mutex);
    ++m_framesIssued;
    if (output.isDrawing()) {
        m_drawingChannel = &channel;
        m_drawingBegan = m_frameBegan;
    } else {
        m_framesDrawn = m_framesIssued;
    }
    m_frameBegan = 0;
}

void Device::request(Channel& channel, Task::Kind kind)
{
    platform::MutexLocker locker(m_mutex);
    Task task;
    task.kind = kind;
    append(channel, move(task));
}

void Device::suspend()
{
    platform::MutexLocker locker(m_mutex);
    m_suspended = true;
    for (Channel* channel : m_live)
        channel->m_frames->setInterrupted(true);
    m_done.broadcast();
    m_work.signal();
    while (m_started && !m_parked)
        m_done.wait(m_mutex);
}

void Device::resume()
{
    platform::MutexLocker locker(m_mutex);
    m_suspended = false;
    for (Channel* channel : m_live)
        channel->m_frames->setInterrupted(false);
    m_work.signal();
    m_done.broadcast();
}

void Device::loseIdleChannels()
{
    platform::MutexLocker locker(m_mutex);
    for (Channel* channel : m_live) {
        if (!channel->isLost() && channel->m_submitted == channel->m_completed) {
            Task task;
            task.kind = Task::Kind::Lose;
            append(*channel, move(task));
        }
    }
}

void Device::park()
{
    if (m_current) {
        m_mutex.unlock();
        glFinish();
        m_mutex.lock();
        endDrawing();
    }
    m_parked = true;
    m_done.broadcast();
    while (m_suspended)
        m_work.wait(m_mutex);
    m_parked = false;
}

void Device::loop()
{
    m_mutex.lock();
    for (;;) {
        if (m_suspended)
            park();
        const bool isDrawing = checkDrawing();
        if (m_suspended)
            continue;
        if (!m_first) {
            if (isDrawing)
                m_work.waitFor(m_mutex, kDrawingCheckInterval);
            else
                m_work.wait(m_mutex);
            continue;
        }
        Entry* const entry = m_first;
        m_first = entry->next;
        if (!m_first)
            m_last = nullptr;
        const bool last = !m_first;
        Channel& channel = *entry->channel;
        m_running = &channel;
        const usize bytes = sizeOf(entry->task);
        const Task::Kind kind = entry->task.kind;
        if (!m_frameBegan && kind == Task::Kind::Commands)
            m_frameBegan = platform::monotonicMicroseconds();
        m_mutex.unlock();
        execute(channel, entry->task);
        entry->task.payloads.clear();
        if (last && m_current)
            glFlush();
        m_mutex.lock();
        track(channel, kind);
        channel.m_queuedBytes -= bytes;
        ++channel.m_completed;
        m_running = nullptr;
        m_done.broadcast();
        m_mutex.unlock();
        destroyAt(entry);
        memory::deallocate(Pool::Script, entry, sizeof(Entry));
        m_mutex.lock();
    }
}

void Device::track(Channel& channel, Task::Kind kind)
{
    if (kind == Task::Kind::Create) {
        m_live.push(&channel);
    } else if (kind == Task::Kind::Destroy) {
        for (usize index = 0; index < m_live.size(); ++index) {
            if (m_live[index] == &channel) {
                m_live[index] = m_live[m_live.size() - 1];
                m_live.resize(m_live.size() - 1);
                break;
            }
        }
    }
}

u32 Device::activeContexts() const
{
    u32 active = 0;
    for (const Channel* channel : m_live)
        active += !channel->isLost();
    return active;
}

bool Device::loseOldestContext()
{
    Channel* oldest = nullptr;
    for (Channel* channel : m_live) {
        if (!channel->isLost() && (!oldest || m_useClock - channel->m_lastUse > m_useClock - oldest->m_lastUse))
            oldest = channel;
    }
    if (!oldest)
        return false;
    oldest->m_renderer->lose();
    __atomic_store_n(&oldest->m_lost, true, __ATOMIC_RELEASE);
    m_current = nullptr;
    return true;
}

bool Device::initialize(Channel& channel, const Task& task)
{
    const bool evicts = task.kind == Task::Kind::Create;
    while (activeContexts() >= kMaximumContexts) {
        if (!evicts || !loseOldestContext())
            return false;
    }
    while (!channel.m_renderer->initialize(task.width, task.height)) {
        if (!evicts || !loseOldestContext())
            return false;
    }
    return true;
}

void Device::execute(Channel& channel, Task& task)
{
    channel.m_lastUse = ++m_useClock;
    if (task.kind == Task::Kind::Create)
        channel.m_renderer = constructAt<Renderer>(memory::allocate(Pool::Script, sizeof(Renderer)), channel.m_options, channel.m_frames);
    Renderer* const renderer = channel.m_renderer;
    if (!renderer)
        return;
    if (m_current != &channel) {
        if (m_current) {
            glFlush();
            platform::MutexLocker locker(m_mutex);
            endDrawing();
        }
        if (!renderer->isLost() && !renderer->makeCurrent())
            renderer->lose();
        m_current = &channel;
    }
    switch (task.kind) {
    case Task::Kind::Create:
    case Task::Kind::Restore:
        if (renderer->isLost() && initialize(channel, task)) {
            channel.m_limits = renderer->limits();
            channel.m_samples = renderer->samples();
        }
        break;
    case Task::Kind::Destroy:
        destroyAt(renderer);
        memory::deallocate(Pool::Script, renderer, sizeof(Renderer));
        channel.m_renderer = nullptr;
        m_current = nullptr;
        {
            platform::MutexLocker locker(m_mutex);
            endDrawing();
        }
        __atomic_store_n(&channel.m_lost, true, __ATOMIC_RELEASE);
        return;
    case Task::Kind::Lose:
        renderer->lose();
        break;
    case Task::Kind::Deliver:
        renderer->deliverFrame();
        break;
    case Task::Kind::Refresh:
        renderer->refreshOutput();
        break;
    case Task::Kind::Commands:
    case Task::Kind::Capture:
        renderer->setDestination(task.destination, task.destinationSize);
        if (!renderer->execute(task.words.data(), task.words.size(), task.payloads))
            renderer->lose();
        if (task.kind == Task::Kind::Capture)
            renderer->capture();
        if (task.frame)
            present(channel, task);
        renderer->setDestination(nullptr, 0);
        channel.m_result = move(renderer->result());
        break;
    }
    if (renderer->isLost())
        m_current = nullptr;
    __atomic_store_n(&channel.m_lost, renderer->isLost(), __ATOMIC_RELEASE);
}

Ref<Channel> Channel::create(const DrawingBufferOptions& options)
{
    return Ref<Channel>::adopt(constructAt<Channel>(memory::allocate(Pool::Script, sizeof(Channel)), options));
}

void Channel::destroy(Channel* channel)
{
    destroyAt(channel);
    memory::deallocate(Pool::Script, channel, sizeof(Channel));
}

Channel::Channel(const DrawingBufferOptions& options)
    : m_options(options)
    , m_frames(FrameStore::create())
{
}

bool Channel::open(u32 width, u32 height)
{
    Task task;
    task.kind = Task::Kind::Create;
    task.width = width;
    task.height = height;
    return complete(move(task)) && !isLost();
}

bool Channel::restore(u32 width, u32 height)
{
    Task task;
    task.kind = Task::Kind::Restore;
    task.width = width;
    task.height = height;
    return complete(move(task)) && !isLost();
}

void Channel::close()
{
    if (m_closed)
        return;
    m_closed = true;
    if (m_surface)
        m_surface->setProducer(nullptr);
    Task task;
    task.kind = Task::Kind::Destroy;
    Device::shared().enqueue(*this, move(task), false);
}

void Channel::submit(Task&& task)
{
    Device::shared().enqueue(*this, move(task), false);
}

bool Channel::complete(Task&& task)
{
    return Device::shared().enqueue(*this, move(task), true);
}

Ref<image::LiveSurface> Channel::present(Task&& task, u32 width, u32 height)
{
    if (!m_surface || m_surface->width() != width || m_surface->height() != height) {
        if (m_surface)
            m_surface->setProducer(nullptr);
        m_surface = image::LiveSurface::create(width, height, !m_options.alpha);
        m_surface->setProducer(this);
    }
    if (++m_lastFrame == 0)
        ++m_lastFrame;
    task.frame = m_lastFrame;
    task.surface = m_surface;
    submit(move(task));
    return m_surface;
}

void Channel::refresh()
{
    Device::shared().request(*this, Task::Kind::Refresh);
}

bool Channel::copyFrame(u32 serial, u32 width, u32 height, u32* output)
{
    return m_frames->copy(serial, width, height, output, [this] { Device::shared().request(*this, Task::Kind::Deliver); });
}

void paceFrames() { Device::shared().paceFrames(); }
void suspend() { Device::shared().suspend(); }
void resume() { Device::shared().resume(); }
void releaseMemory() { Device::shared().loseIdleChannels(); }

}
