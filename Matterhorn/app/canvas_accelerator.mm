#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <UIKit/UIKit.h>
#include <sys/mman.h>

#include "canvas_accelerator.h"
#include "canvas_renderer.h"
#include "platform/thread.h"

namespace mh::paint {

namespace {

constexpr u32 kMaximumFailures = 2;
constexpr i64 kIdleSeconds = 3;
constexpr usize kDriverAddressSpace = 64u << 20;

struct Accelerator {
    platform::Mutex mutex;
    EAGLContext* context { nil };
    CanvasRenderer* renderer { nullptr };
    u32 failures { 0 };
    u32 drawings { 0 };
    bool observing { false };
    bool awaitsIdle { false };
    bool allowed { false };

    void observe();
    void allow(bool value);
    void discard();
    bool prepare();
    void release();
    void releaseWhenIdle();
};

Accelerator& accelerator()
{
    static Accelerator* const shared = constructAt<Accelerator>(memory::allocate(Pool::Raster, sizeof(Accelerator)));
    return *shared;
}

void Accelerator::allow(bool value)
{
    platform::MutexLocker locker(mutex);
    if (allowed && !value)
        release();
    allowed = value;
}

void Accelerator::discard()
{
    platform::MutexLocker locker(mutex);
    if (allowed)
        release();
}

void Accelerator::observe()
{
    observing = true;
    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:nil usingBlock:^(NSNotification*) { allow(false); }];
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification*) { allow(false); }];
    [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:nil usingBlock:^(NSNotification*) { allow(true); }];
    [center addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(NSNotification*) { discard(); }];
    UIApplication* application = [UIApplication sharedApplication];
    allowed = !application || application.applicationState == UIApplicationStateActive;
}

bool Accelerator::prepare()
{
    if (context)
        return [EAGLContext setCurrentContext:context];
    context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
    if (!context || ![EAGLContext setCurrentContext:context])
        return false;
    renderer = constructAt<CanvasRenderer>(memory::allocate(Pool::Raster, sizeof(CanvasRenderer)));
    return renderer->initialize();
}

void Accelerator::release()
{
    if (renderer) {
        destroyAt(renderer);
        memory::deallocate(Pool::Raster, renderer, sizeof(CanvasRenderer));
        renderer = nullptr;
    }
    [EAGLContext setCurrentContext:nil];
    [context release];
    context = nil;
}

void Accelerator::releaseWhenIdle()
{
    if (awaitsIdle)
        return;
    awaitsIdle = true;
    const u32 seen = drawings;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, kIdleSeconds * static_cast<i64>(NSEC_PER_SEC)), dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        platform::MutexLocker locker(mutex);
        awaitsIdle = false;
        if (!context)
            return;
        if (drawings == seen)
            release();
        else
            releaseWhenIdle();
    });
}

}

bool hasDriverAddressSpace()
{
    void* const address = mmap(nullptr, kDriverAddressSpace, PROT_NONE, MAP_PRIVATE | MAP_ANON, -1, 0);
    if (address == MAP_FAILED)
        return false;
    munmap(address, kDriverAddressSpace);
    return true;
}

CanvasAcceleration canvasAcceleration()
{
    Accelerator& shared = accelerator();
    platform::MutexLocker locker(shared.mutex);
    if (shared.failures >= kMaximumFailures)
        return CanvasAcceleration::Unavailable;
    if (!shared.observing) {
        @autoreleasepool {
            shared.observe();
        }
    }
    if (!shared.allowed || !hasDriverAddressSpace())
        return CanvasAcceleration::Unavailable;
    return shared.context ? CanvasAcceleration::Ready : CanvasAcceleration::Cold;
}

bool drawCanvasBatch(const CanvasBatch& batch, u8* pixels)
{
    Accelerator& shared = accelerator();
    platform::MutexLocker locker(shared.mutex);
    if (!shared.allowed || shared.failures >= kMaximumFailures || !hasDriverAddressSpace())
        return false;
    @autoreleasepool {
        if (shared.prepare() && shared.renderer->draw(batch, pixels)) {
            [EAGLContext setCurrentContext:nil];
            ++shared.drawings;
            shared.releaseWhenIdle();
            return true;
        }
        shared.release();
        ++shared.failures;
        return false;
    }
}

}
