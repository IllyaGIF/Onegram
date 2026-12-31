#import <Foundation/Foundation.h>

#include <Block.h>
#include <libkern/OSAtomic.h>
#include <mach/mach_time.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

using Block = void (^)(void);

namespace mh::dispatch {

struct Queue;

constexpr unsigned long long kNanosecondsPerSecond = 1000000000;
constexpr size_t kWorkerStackSize = 512 * 1024;

struct Work {
    Work* next;
    Block block;
};

struct Completion {
    pthread_mutex_t mutex;
    pthread_cond_t condition;
    bool finished;
};

struct DelayedWork {
    Queue* queue;
    unsigned long long deadline;
    Block block;
};

enum class QueueKind {
    Serial,
    Concurrent,
    Main,
};

namespace {

[[noreturn]] void failed(const char* step)
{
    NSLog(@"dispatch: %s", step);
    abort();
}

unsigned long long uptime()
{
    static mach_timebase_info_data_t scale;
    if (!scale.denom)
        mach_timebase_info(&scale);
    const unsigned long long ticks = mach_absolute_time();
    return ticks / scale.denom * scale.numer + ticks % scale.denom * scale.numer / scale.denom;
}

void run(Block block)
{
    NSAutoreleasePool* pool = [[NSAutoreleasePool alloc] init];
    block();
    [pool drain];
    Block_release(block);
}

void startThread(void* (*entry)(void*), void* argument, bool lowPriority)
{
    pthread_attr_t attributes;
    pthread_attr_init(&attributes);
    pthread_attr_setdetachstate(&attributes, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&attributes, kWorkerStackSize);
    if (lowPriority) {
        sched_param parameters;
        pthread_attr_getschedparam(&attributes, &parameters);
        parameters.sched_priority = (sched_get_priority_min(SCHED_OTHER) + parameters.sched_priority) / 2;
        pthread_attr_setinheritsched(&attributes, PTHREAD_EXPLICIT_SCHED);
        pthread_attr_setschedparam(&attributes, &parameters);
    }
    pthread_t thread;
    if (pthread_create(&thread, &attributes, entry, argument))
        failed("thread");
    pthread_attr_destroy(&attributes);
}

}

struct Queue {
    pthread_mutex_t mutex;
    Work* first;
    Work* last;
    volatile int32_t references;
    QueueKind kind;
    bool draining;
    bool lowPriority;
};

extern Queue mainQueue __asm__("__dispatch_main_q");
Queue* createQueue(const char* label, void* attributes) __asm__("_dispatch_queue_create");
Queue* globalQueue(long priority, unsigned long flags) __asm__("_dispatch_get_global_queue");
void setTarget(Queue* queue, Queue* target) __asm__("_dispatch_set_target_queue");
void retain(Queue* queue) __asm__("_dispatch_retain");
void release(Queue* queue) __asm__("_dispatch_release");
void async(Queue* queue, Block block) __asm__("_dispatch_async");
void sync(Queue* queue, Block block) __asm__("_dispatch_sync");
unsigned long long timeAfter(unsigned long long when, long long delta) __asm__("_dispatch_time");
void after(unsigned long long when, Queue* queue, Block block) __asm__("_dispatch_after");
void once(long* predicate, Block block) __asm__("_dispatch_once");

Queue mainQueue = { PTHREAD_MUTEX_INITIALIZER, nullptr, nullptr, 1, QueueKind::Main, false, false };

namespace {

Queue defaultQueue = { PTHREAD_MUTEX_INITIALIZER, nullptr, nullptr, 1, QueueKind::Concurrent, false, false };
Queue backgroundQueue = { PTHREAD_MUTEX_INITIALIZER, nullptr, nullptr, 1, QueueKind::Concurrent, false, true };
CFRunLoopSourceRef mainSource;
pthread_once_t mainSourceOnce = PTHREAD_ONCE_INIT;
pthread_mutex_t onceMutex = PTHREAD_MUTEX_INITIALIZER;
pthread_cond_t onceCondition = PTHREAD_COND_INITIALIZER;

Work* takeFirst(Queue& queue)
{
    pthread_mutex_lock(&queue.mutex);
    Work* const work = queue.first;
    if (work) {
        queue.first = work->next;
        if (!queue.first)
            queue.last = nullptr;
    } else {
        queue.draining = false;
    }
    pthread_mutex_unlock(&queue.mutex);
    return work;
}

void drain(Queue& queue)
{
    while (Work* const work = takeFirst(queue)) {
        const Block block = work->block;
        free(work);
        run(block);
    }
}

void drainMain(void*)
{
    drain(mainQueue);
}

void createMainSource()
{
    CFRunLoopSourceContext context;
    memset(&context, 0, sizeof(context));
    context.perform = &drainMain;
    mainSource = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context);
    CFRunLoopAddSource(CFRunLoopGetMain(), mainSource, kCFRunLoopCommonModes);
}

}

void retain(Queue* queue)
{
    OSAtomicIncrement32Barrier(&queue->references);
}

void release(Queue* queue)
{
    if (OSAtomicDecrement32Barrier(&queue->references))
        return;
    pthread_mutex_destroy(&queue->mutex);
    free(queue);
}

namespace {

void* drainSerial(void* argument)
{
    Queue* const queue = static_cast<Queue*>(argument);
    drain(*queue);
    release(queue);
    return nullptr;
}

void* runSingle(void* argument)
{
    run(reinterpret_cast<Block>(argument));
    return nullptr;
}

}

Queue* createQueue(const char*, void*)
{
    Queue* const queue = static_cast<Queue*>(calloc(1, sizeof(Queue)));
    if (!queue)
        return nullptr;
    pthread_mutex_init(&queue->mutex, nullptr);
    queue->references = 1;
    queue->kind = QueueKind::Serial;
    return queue;
}

Queue* globalQueue(long priority, unsigned long)
{
    return priority < 0 ? &backgroundQueue : &defaultQueue;
}

void setTarget(Queue* queue, Queue* target)
{
    pthread_mutex_lock(&queue->mutex);
    queue->lowPriority = target->lowPriority;
    pthread_mutex_unlock(&queue->mutex);
}

void async(Queue* queue, Block block)
{
    const Block copy = Block_copy(block);
    if (queue->kind == QueueKind::Concurrent) {
        startThread(&runSingle, copy, queue->lowPriority);
        return;
    }
    Work* const work = static_cast<Work*>(malloc(sizeof(Work)));
    if (!work || !copy)
        failed("memory");
    work->next = nullptr;
    work->block = copy;
    pthread_mutex_lock(&queue->mutex);
    if (queue->last)
        queue->last->next = work;
    else
        queue->first = work;
    queue->last = work;
    const bool starts = !queue->draining;
    const bool lowPriority = queue->lowPriority;
    queue->draining = true;
    pthread_mutex_unlock(&queue->mutex);
    if (queue->kind == QueueKind::Main) {
        pthread_once(&mainSourceOnce, &createMainSource);
        CFRunLoopSourceSignal(mainSource);
        CFRunLoopWakeUp(CFRunLoopGetMain());
    } else if (starts) {
        retain(queue);
        startThread(&drainSerial, queue, lowPriority);
    }
}

void sync(Queue* queue, Block block)
{
    if (queue->kind == QueueKind::Concurrent) {
        block();
        return;
    }
    Completion completion = { PTHREAD_MUTEX_INITIALIZER, PTHREAD_COND_INITIALIZER, false };
    Completion* const waiting = &completion;
    async(queue, ^{
        block();
        pthread_mutex_lock(&waiting->mutex);
        waiting->finished = true;
        pthread_cond_signal(&waiting->condition);
        pthread_mutex_unlock(&waiting->mutex);
    });
    pthread_mutex_lock(&completion.mutex);
    while (!completion.finished)
        pthread_cond_wait(&completion.condition, &completion.mutex);
    pthread_mutex_unlock(&completion.mutex);
    pthread_cond_destroy(&completion.condition);
    pthread_mutex_destroy(&completion.mutex);
}

unsigned long long timeAfter(unsigned long long when, long long delta)
{
    if (when == ~0ull)
        return when;
    const unsigned long long base = when ? when : uptime();
    if (delta < 0)
        return base > static_cast<unsigned long long>(-delta) ? base + delta : 1;
    return base + delta;
}

namespace {

void* waitAndDispatch(void* argument)
{
    DelayedWork* const work = static_cast<DelayedWork*>(argument);
    for (unsigned long long now = uptime(); now < work->deadline; now = uptime()) {
        const unsigned long long remaining = work->deadline - now;
        const timespec pause = { static_cast<time_t>(remaining / kNanosecondsPerSecond), static_cast<long>(remaining % kNanosecondsPerSecond) };
        nanosleep(&pause, nullptr);
    }
    async(work->queue, work->block);
    Block_release(work->block);
    release(work->queue);
    free(work);
    return nullptr;
}

}

void after(unsigned long long when, Queue* queue, Block block)
{
    if (when == ~0ull)
        return;
    DelayedWork* const work = static_cast<DelayedWork*>(malloc(sizeof(DelayedWork)));
    if (!work)
        failed("memory");
    work->queue = queue;
    work->deadline = when;
    work->block = Block_copy(block);
    retain(queue);
    startThread(&waitAndDispatch, work, false);
}

void once(long* predicate, Block block)
{
    pthread_mutex_lock(&onceMutex);
    while (*predicate == 1)
        pthread_cond_wait(&onceCondition, &onceMutex);
    const bool first = !*predicate;
    if (first)
        *predicate = 1;
    pthread_mutex_unlock(&onceMutex);
    if (!first)
        return;
    block();
    pthread_mutex_lock(&onceMutex);
    OSMemoryBarrier();
    *predicate = ~0l;
    pthread_cond_broadcast(&onceCondition);
    pthread_mutex_unlock(&onceMutex);
}

}
