#import <Foundation/Foundation.h>

#include "device/device_hub.h"

@interface MHMotionSource : NSObject {
    id _manager;
    void (^_handler)(const mh::device::SensorReport&);
    int _frame;
    BOOL _fused;
    BOOL _running;
    NSUInteger _session;
}

- (id)initWithHandler:(void (^)(const mh::device::SensorReport&))handler;
- (void)setDemand:(const mh::device::SensorDemand&)demand;
- (void)stop;

@end
