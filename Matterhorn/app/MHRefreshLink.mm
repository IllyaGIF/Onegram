#import "MHRefreshLink.h"

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

namespace {

constexpr NSInteger kRefreshesBetweenMeasurements = 60;
constexpr double kMicrosecondsPerSecond = 1000000;

}

@interface MHRefreshLink ()

- (void)refreshRequested;
- (void)updatePaused;
- (void)displayRefreshed:(CADisplayLink*)link;

@end

namespace {

void performRequest(void* info)
{
    [static_cast<MHRefreshLink*>(info) refreshRequested];
}

}

@implementation MHRefreshLink

@synthesize requestSource = _requestSource;
@synthesize suspended = _suspended;

- (id)initWithHost:(mh::app::EngineHost*)host
{
    self = [super init];
    if (!self)
        return nil;
    _host = host;
    CFRunLoopSourceContext context {};
    context.info = self;
    context.perform = &performRequest;
    _requestSource = CFRunLoopSourceCreate(kCFAllocatorDefault, 0, &context);
    CFRunLoopAddSource(CFRunLoopGetMain(), _requestSource, kCFRunLoopCommonModes);
    CFRunLoopAddSource(CFRunLoopGetMain(), _requestSource, (CFStringRef)UITrackingRunLoopMode);
    return self;
}

- (void)dealloc
{
    CFRelease(_requestSource);
    [super dealloc];
}

- (void)invalidate
{
    CFRunLoopSourceInvalidate(_requestSource);
    [_displayLink invalidate];
    _displayLink = nil;
}

- (void)setSuspended:(BOOL)suspended
{
    _suspended = suspended;
    [self updatePaused];
}

- (void)refreshRequested
{
    _requested = YES;
    if (!_displayLink) {
        _displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayRefreshed:)];
        _displayLink.frameInterval = kRefreshesBetweenMeasurements;
        _displayLink.paused = YES;
        [_displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    }
    [self updatePaused];
}

- (void)updatePaused
{
    _displayLink.paused = _suspended || !_requested;
}

- (void)displayRefreshed:(CADisplayLink*)link
{
    const mh::u32 period = static_cast<mh::u32>(link.duration * kMicrosecondsPerSecond + 0.5);
    if (!period)
        return;
    _requested = _host->synchronizeRefresh(static_cast<mh::u64>(link.timestamp * kMicrosecondsPerSecond), period);
    [self updatePaused];
}

@end
