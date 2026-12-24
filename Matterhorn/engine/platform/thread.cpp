#include "platform/thread.h"

#include "base/check.h"

#include <sys/time.h>
#include <time.h>

#if defined(__APPLE__)
#include <dlfcn.h>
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
    MH_CHECK(pthread_cond_init(&m_condition, nullptr) == 0);
}

ConditionVariable::~ConditionVariable()
{
    pthread_cond_destroy(&m_condition);
}

bool ConditionVariable::waitFor(Mutex& mutex, u32 milliseconds)
{
    timeval now;
    gettimeofday(&now, nullptr);
    u64 nanoseconds = static_cast<u64>(now.tv_usec) * 1000u + static_cast<u64>(milliseconds % 1000) * 1000000u;
    timespec deadline;
    deadline.tv_sec = now.tv_sec + static_cast<time_t>(milliseconds / 1000) + static_cast<time_t>(nanoseconds / 1000000000u);
    deadline.tv_nsec = static_cast<long>(nanoseconds % 1000000000u);
    return pthread_cond_timedwait(&m_condition, mutex.native(), &deadline) == 0;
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
