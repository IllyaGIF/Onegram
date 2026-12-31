#pragma once

#include "base/compiler.h"

#include <pthread.h>

namespace mh::platform {

class Mutex {
public:
    Mutex();
    ~Mutex();

    Mutex(const Mutex&) = delete;
    Mutex& operator=(const Mutex&) = delete;

    void lock() { pthread_mutex_lock(&m_mutex); }
    void unlock() { pthread_mutex_unlock(&m_mutex); }
    pthread_mutex_t* native() { return &m_mutex; }

private:
    pthread_mutex_t m_mutex;
};

class MutexLocker {
public:
    explicit MutexLocker(Mutex& mutex)
        : m_mutex(mutex)
    {
        m_mutex.lock();
    }

    ~MutexLocker() { m_mutex.unlock(); }

    MutexLocker(const MutexLocker&) = delete;
    MutexLocker& operator=(const MutexLocker&) = delete;

private:
    Mutex& m_mutex;
};

class ConditionVariable {
public:
    ConditionVariable();
    ~ConditionVariable();

    ConditionVariable(const ConditionVariable&) = delete;
    ConditionVariable& operator=(const ConditionVariable&) = delete;

    void wait(Mutex& mutex) { pthread_cond_wait(&m_condition, mutex.native()); }
    bool waitFor(Mutex& mutex, u32 milliseconds);
    void signal() { pthread_cond_signal(&m_condition); }
    void broadcast() { pthread_cond_broadcast(&m_condition); }

private:
    pthread_cond_t m_condition;
};

enum class SteadyPriority : i32 {
    Script = 4,
    Raster = 6,
};

void holdPriority(SteadyPriority priority);

class Thread {
public:
    using Entry = void (*)(void* context);

    Thread() = default;
    ~Thread();

    Thread(const Thread&) = delete;
    Thread& operator=(const Thread&) = delete;

    bool start(Entry entry, void* context, usize stackSize, const char* name);
    void join();
    bool isRunning() const { return m_started; }

private:
    static void* trampoline(void* self);

    pthread_t m_thread {};
    Entry m_entry { nullptr };
    void* m_context { nullptr };
    const char* m_name { nullptr };
    bool m_started { false };
};

}
