#import <Foundation/Foundation.h>

#include "engine_host.h"

@class MHMotionSource;

@interface MHDeviceCenter : NSObject {
    mh::app::EngineHost* _host;
    BOOL _background;
    id _locationManager;
    mh::device::LocationMode _locationMode;
    BOOL _locating;
    BOOL _located;
    NSMutableArray* _locationDecisions;
    MHMotionSource* _motion;
    mh::device::SensorDemand _sensorDemand;
}

- (id)initWithHost:(mh::app::EngineHost*)host;
- (void)applyRequest:(mh::device::Request&)request;
- (void)authorizeTopic:(mh::device::PermissionTopic)topic completion:(void (^)(void))completion;
- (void)invalidate;

@end
