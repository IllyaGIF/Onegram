#include "platform/thread.h"

#include "base/check.h"

#include <time.h>

#if defined(__APPLE__)
#include <dlfcn.h>
#include <mach/mach.h>
#include <unistd.h>
#endif

namespace mh::platform {

namespace {

void nameCurrentThread(const char* name)
{
    if (!name)
        return;
#if defined(__APPLE__)
    using SetName = int (*)(const char*);
    SetName setName = reinterpret_cast<SetName>(dlsym(RTLD_DEFAULT, "pthread_setname_np"));
    if (setName)
        setName(name);
#else
    char truncated[16];
    usize index = 0;
    while (index < 15 && name[index]) {
        truncated[index] = name[index];
        ++index;
    }
    truncated[index] = '\0';
    pthread_setname_np(pthread_self(), truncated);
#endif
}

}

void holdPriority(SteadyPriority priority)
{
#if defined(__APPLE__)
    if (sysconf(_SC_NPROCESSORS_CONF) < 2)
        return;
    const mach_port_t thread = pthread_mach_thread_np(pthread_self());
    thread_extended_policy_data_t steady { false };
    thread_policy_set(thread, THREAD_EXTENDED_POLICY, reinterpret_cast<thread_policy_t>(&steady), THREAD_EXTENDED_POLICY_COUNT);
    thread_precedence_policy_data_t precedence { static_cast<integer_t>(priority) };
    thread_policy_set(thread, THREAD_PRECEDENCE_POLICY, reinterpret_cast<thread_policy_t>(&precedence), THREAD_PRECEDENCE_POLICY_COUNT);
#else
    static_cast<void>(priority);
#endif
}

Mutex::Mutex()
{
    MH_CHECK(pthread_mutex_init(&m_mutex, nullptr) == 0);
}

Mutex::~Mutex()
{
    pthread_mutex_destroy(&m_mutex);
}

ConditionVariable::ConditionVariable()
{
#if defined(__APPLE__)
    MH_CHECK(pthread_cond_init(&m_condition, nullptr) == 0);
#else
    pthread_condattr_t attributes;
    MH_CHECK(pthread_condattr_init(&attributes) == 0);
    MH_CHECK(pthread_condattr_setclock(&attributes, CLOCK_MONOTONIC) == 0);
    MH_CHECK(pthread_cond_init(&m_condition, &attributes) == 0);
    pthread_condattr_destroy(&attributes);
#endif
}

ConditionVariable::~ConditionVariable()
{
    pthread_cond_destroy(&m_condition);
}

bool ConditionVariable::waitFor(Mutex& mutex, u32 milliseconds)
{
    timespec duration;
    duration.tv_sec = static_cast<time_t>(milliseconds / 1000);
    duration.tv_nsec = static_cast<long>(milliseconds % 1000) * 1000000;
#if defined(__APPLE__)
    return pthread_cond_timedwait_relative_np(&m_condition, mutex.native(), &duration) == 0;
#else
    timespec deadline;
    clock_gettime(CLOCK_MONOTONIC, &deadline);
    deadline.tv_sec += duration.tv_sec;
    deadline.tv_nsec += duration.tv_nsec;
    if (deadline.tv_nsec >= 1000000000) {
        deadline.tv_nsec -= 1000000000;
        ++deadline.tv_sec;
    }
    return pthread_cond_timedwait(&m_condition, mutex.native(), &deadline) == 0;
#endif
}

Thread::~Thread()
{
    MH_CHECK(!m_started);
}

void* Thread::trampoline(void* self)
{
    Thread* thread = static_cast<Thread*>(self);
    nameCurrentThread(thread->m_name);
    thread->m_entry(thread->m_context);
    return nullptr;
}

bool Thread::start(Entry entry, void* context, usize stackSize, const char* name)
{
    MH_CHECK(!m_started);
    m_entry = entry;
    m_context = context;
    m_name = name;
    pthread_attr_t attributes;
    if (pthread_attr_init(&attributes) != 0)
        return false;
    if (stackSize && pthread_attr_setstacksize(&attributes, stackSize) != 0) {
        pthread_attr_destroy(&attributes);
        return false;
    }
    bool created = pthread_create(&m_thread, &attributes, &trampoline, this) == 0;
    pthread_attr_destroy(&attributes);
    m_started = created;
    return created;
}

void Thread::join()
{
    if (!m_started)
        return;
    pthread_join(m_thread, nullptr);
    m_started = false;
}

}
