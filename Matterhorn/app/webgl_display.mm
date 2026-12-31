#import <OpenGLES/EAGL.h>
#import <OpenGLES/ES2/gl.h>
#import <OpenGLES/ES2/glext.h>
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#include <dlfcn.h>

#include "base/memory.h"
#include "canvas_accelerator.h"
#include "webgl/display.h"
#include "webgl/webgl.h"

namespace mh::webgl {

namespace {

constexpr usize kMemoryShare = 4;
constexpr usize kMaximumMemory = 512u << 20;

usize deviceMemoryBudget()
{
    static const usize budget = static_cast<usize>(min<u64>([NSProcessInfo processInfo].physicalMemory / kMemoryShare, kMaximumMemory));
    return budget;
}

CAEAGLLayer* createLayer(const image::LiveSurface& surface)
{
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CAEAGLLayer* const layer = [[CAEAGLLayer alloc] init];
    layer.anchorPoint = CGPointZero;
    layer.bounds = CGRectMake(0, 0, surface.width(), surface.height());
    layer.opaque = surface.isOpaque();
    layer.drawableProperties = [NSDictionary dictionaryWithObjectsAndKeys:[NSNumber numberWithBool:NO], kEAGLDrawablePropertyRetainedBacking,
        kEAGLColorFormatRGBA8, kEAGLDrawablePropertyColorFormat, nil];
    [CATransaction commit];
    return layer;
}

void releaseLayer(void* layer)
{
    [static_cast<CAEAGLLayer*>(layer) release];
}

class EaglDisplay final : public Display {
public:
    explicit EaglDisplay(EAGLContext* context)
        : m_context(context)
    {
    }

    bool makeCurrent() override
    {
        @autoreleasepool {
            return [EAGLContext setCurrentContext:m_context];
        }
    }
    bool attachRenderbuffer(image::LiveSurface& surface) override
    {
        @autoreleasepool {
            if (!surface.layer())
                surface.adoptLayer(createLayer(surface), &releaseLayer);
            return [m_context renderbufferStorage:GL_RENDERBUFFER fromDrawable:static_cast<CAEAGLLayer*>(surface.layer())];
        }
    }
    bool presentRenderbuffer() override
    {
        @autoreleasepool {
            return [m_context presentRenderbuffer:GL_RENDERBUFFER];
        }
    }
    void setOpaque(image::LiveSurface& surface, bool opaque) override
    {
        @autoreleasepool {
            [CATransaction begin];
            [CATransaction setDisableActions:YES];
            static_cast<CAEAGLLayer*>(surface.layer()).opaque = opaque;
            [CATransaction commit];
        }
    }
    void* procedure(const char* name) override { return dlsym(RTLD_DEFAULT, name); }
    usize memoryBudget() const override { return deviceMemoryBudget(); }
    void release() override
    {
        @autoreleasepool {
            [EAGLContext setCurrentContext:nil];
            [m_context release];
        }
        destroyAt(this);
        memory::deallocate(Pool::Script, this, sizeof(EaglDisplay));
    }

private:
    EAGLContext* m_context;
};

bool supportsShaders()
{
    @autoreleasepool {
        EAGLContext* const context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
        [context release];
        return context != nil;
    }
}

void observeApplication()
{
    NSNotificationCenter* const center = [NSNotificationCenter defaultCenter];
    [center addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:nil usingBlock:^(NSNotification*) { suspend(); }];
    [center addObserverForName:UIApplicationWillEnterForegroundNotification object:nil queue:nil usingBlock:^(NSNotification*) { resume(); }];
    [center addObserverForName:UIApplicationDidReceiveMemoryWarningNotification object:nil queue:nil usingBlock:^(NSNotification*) { releaseMemory(); }];
    UIApplication* const application = [UIApplication sharedApplication];
    if (application && application.applicationState == UIApplicationStateBackground)
        suspend();
}

}

bool displayAvailable()
{
    static const bool available = supportsShaders();
    return available;
}

Display* createDisplay()
{
    @autoreleasepool {
        static dispatch_once_t once;
        dispatch_once(&once, ^{ observeApplication(); });
        if (!paint::hasDriverAddressSpace())
            return nullptr;
        EAGLContext* const context = [[EAGLContext alloc] initWithAPI:kEAGLRenderingAPIOpenGLES2];
        return context ? constructAt<EaglDisplay>(memory::allocate(Pool::Script, sizeof(EaglDisplay)), context) : nullptr;
    }
}

}
