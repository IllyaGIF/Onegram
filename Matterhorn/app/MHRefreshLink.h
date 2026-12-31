#import <Foundation/Foundation.h>

#include "engine_host.h"

@class CADisplayLink;

@interface MHRefreshLink : NSObject {
    mh::app::EngineHost* _host;
    CADisplayLink* _displayLink;
    CFRunLoopSourceRef _requestSource;
    BOOL _requested;
    BOOL _suspended;
}

@property (nonatomic, readonly) CFRunLoopSourceRef requestSource;
@property (nonatomic, assign, getter=isSuspended) BOOL suspended;

- (id)initWithHost:(mh::app::EngineHost*)host;
- (void)invalidate;

@end
