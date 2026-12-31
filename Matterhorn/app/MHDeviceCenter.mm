#import "MHDeviceCenter.h"

#import "MHMotionSource.h"

#import <CoreLocation/CoreLocation.h>
#import <UIKit/UIKit.h>

#include <dlfcn.h>

namespace {

NSString* const kLocationUsageKey = @"NSLocationWhenInUseUsageDescription";
constexpr NSTimeInterval kOldestFix = 15;
constexpr NSTimeInterval kSearchTime = 10;
constexpr CLLocationAccuracy kPreciseAccuracy = -1;
constexpr CLLocationAccuracy kCoarseAccuracy = 100;

Class locationManagerClass()
{
    static Class found = [] {
        dlopen("/System/Library/Frameworks/CoreLocation.framework/CoreLocation", RTLD_LAZY);
        return NSClassFromString(@"CLLocationManager");
    }();
    return found;
}

BOOL asksForAuthorization()
{
    return [locationManagerClass() instancesRespondToSelector:@selector(requestWhenInUseAuthorization)];
}

BOOL canUseLocation()
{
    return [locationManagerClass() respondsToSelector:@selector(authorizationStatus)] && (!asksForAuthorization() || [[NSBundle mainBundle] objectForInfoDictionaryKey:kLocationUsageKey]);
}

BOOL isLocationRefused()
{
    const CLAuthorizationStatus status = [locationManagerClass() authorizationStatus];
    return ![locationManagerClass() locationServicesEnabled] || status == kCLAuthorizationStatusDenied || status == kCLAuthorizationStatusRestricted;
}

}

@interface NSObject (MHLocationAuthorization)
- (void)requestWhenInUseAuthorization;
@end

@interface MHDeviceCenter () <CLLocationManagerDelegate>
- (void)updateLocation;
- (void)updateSensors;
- (void)startLocation;
- (void)reportLocationStatus:(mh::device::LocationStatus)status;
- (void)settleLocation;
- (void)enterBackground;
- (void)leaveBackground;
@end

@implementation MHDeviceCenter

- (id)initWithHost:(mh::app::EngineHost*)host
{
    self = [super init];
    if (!self)
        return nil;
    _host = host;
    _locationDecisions = [[NSMutableArray alloc] init];
    NSNotificationCenter* center = [NSNotificationCenter defaultCenter];
    [center addObserver:self selector:@selector(enterBackground) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [center addObserver:self selector:@selector(leaveBackground) name:UIApplicationWillEnterForegroundNotification object:nil];
    _background = [UIApplication sharedApplication].applicationState == UIApplicationStateBackground;
    return self;
}

- (void)dealloc
{
    [self invalidate];
    [_locationDecisions release];
    [_motion release];
    [super dealloc];
}

- (void)invalidate
{
    _host = nullptr;
    [_motion stop];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [NSObject cancelPreviousPerformRequestsWithTarget:self];
    [_locationDecisions removeAllObjects];
    [_locationManager setDelegate:nil];
    [_locationManager stopUpdatingLocation];
    [_locationManager release];
    _locationManager = nil;
}

- (void)enterBackground
{
    _background = YES;
    [self updateLocation];
    [self updateSensors];
}

- (void)leaveBackground
{
    _background = NO;
    [self updateLocation];
    [self updateSensors];
}

- (void)applyRequest:(mh::device::Request&)request
{
    switch (request.type) {
    case mh::device::Request::Type::Location:
        _locationMode = request.location;
        [self updateLocation];
        break;
    case mh::device::Request::Type::Sensors:
        _sensorDemand = request.sensors;
        [self updateSensors];
        break;
    case mh::device::Request::Type::AskPermission:
    case mh::device::Request::Type::CancelPermission:
    case mh::device::Request::Type::ShowNotification:
    case mh::device::Request::Type::CloseNotification:
        break;
    }
}

- (void)authorizeTopic:(mh::device::PermissionTopic)topic completion:(void (^)(void))completion
{
    if (topic != mh::device::PermissionTopic::Location || !canUseLocation() || isLocationRefused()
        || [locationManagerClass() authorizationStatus] != kCLAuthorizationStatusNotDetermined) {
        completion();
        return;
    }
    [_locationDecisions addObject:[[completion copy] autorelease]];
    [self startLocation];
}

- (void)updateSensors
{
    if (!_host)
        return;
    if (!_motion && !_sensorDemand.isEmpty()) {
        __block MHDeviceCenter* center = self;
        _motion = [[MHMotionSource alloc] initWithHandler:^(const mh::device::SensorReport& reading) {
            mh::device::Report report;
            report.type = mh::device::Report::Type::Sensors;
            report.sensors = reading;
            if (center->_host)
                center->_host->reportDevice(mh::move(report));
        }];
    }
    [_motion setDemand:_background ? mh::device::SensorDemand() : _sensorDemand];
}

- (void)updateLocation
{
    if (!_host)
        return;
    if (_background || (_locationMode == mh::device::LocationMode::Off && ![_locationDecisions count])) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reportMissingLocation) object:nil];
        [_locationManager stopUpdatingLocation];
        _locating = NO;
        return;
    }
    if (!canUseLocation()) {
        [self reportLocationStatus:mh::device::LocationStatus::Unavailable];
        return;
    }
    if (isLocationRefused()) {
        [self reportLocationStatus:mh::device::LocationStatus::Denied];
        return;
    }
    [self startLocation];
}

- (void)startLocation
{
    if (!_locationManager) {
        _locationManager = [[locationManagerClass() alloc] init];
        [_locationManager setDelegate:self];
    }
    [_locationManager setDesiredAccuracy:_locationMode == mh::device::LocationMode::Precise ? kPreciseAccuracy : kCoarseAccuracy];
    if (_locating)
        return;
    if (asksForAuthorization() && [locationManagerClass() authorizationStatus] == kCLAuthorizationStatusNotDetermined) {
        [_locationManager requestWhenInUseAuthorization];
        return;
    }
    _locating = YES;
    _located = NO;
    [_locationManager startUpdatingLocation];
}

- (void)reportLocationStatus:(mh::device::LocationStatus)status
{
    if (!_host || _locationMode == mh::device::LocationMode::Off)
        return;
    mh::device::Report report;
    report.type = mh::device::Report::Type::Location;
    report.location.status = status;
    _host->reportDevice(mh::move(report));
}

- (void)reportMissingLocation
{
    if (_locating && !_located)
        [self reportLocationStatus:mh::device::LocationStatus::Unavailable];
}

- (void)settleLocation
{
    NSArray* decisions = [[_locationDecisions copy] autorelease];
    [_locationDecisions removeAllObjects];
    for (void (^decision)(void) in decisions)
        decision();
}

- (void)locationManager:(CLLocationManager*)manager didChangeAuthorizationStatus:(CLAuthorizationStatus)status
{
    if (!_host || status == kCLAuthorizationStatusNotDetermined)
        return;
    [self settleLocation];
    [self updateLocation];
}

- (void)reportLocation:(CLLocation*)location
{
    if (!_host)
        return;
    [self settleLocation];
    if (_locationMode == mh::device::LocationMode::Off) {
        [self updateLocation];
        return;
    }
    if (location.horizontalAccuracy < 0 || -[location.timestamp timeIntervalSinceNow] > kOldestFix)
        return;
    _located = YES;
    mh::device::Report report;
    report.type = mh::device::Report::Type::Location;
    mh::device::LocationReport& found = report.location;
    found.status = mh::device::LocationStatus::Found;
    found.latitude = location.coordinate.latitude;
    found.longitude = location.coordinate.longitude;
    found.accuracy = location.horizontalAccuracy;
    if (location.verticalAccuracy >= 0) {
        found.altitude = location.altitude;
        found.altitudeAccuracy = location.verticalAccuracy;
    }
    if (location.course >= 0)
        found.heading = location.course;
    if (location.speed >= 0)
        found.speed = location.speed;
    found.epochMilliseconds = [location.timestamp timeIntervalSince1970] * 1000;
    _host->reportDevice(mh::move(report));
}

- (void)locationManager:(CLLocationManager*)manager didUpdateToLocation:(CLLocation*)location fromLocation:(CLLocation*)previous
{
    [self reportLocation:location];
}

- (void)locationManager:(CLLocationManager*)manager didUpdateLocations:(NSArray*)locations
{
    if ([locations count])
        [self reportLocation:[locations lastObject]];
}

- (void)locationManager:(CLLocationManager*)manager didFailWithError:(NSError*)error
{
    if (!_host)
        return;
    if ([error code] == kCLErrorDenied) {
        [_locationManager stopUpdatingLocation];
        _locating = NO;
        [self settleLocation];
        [self reportLocationStatus:mh::device::LocationStatus::Denied];
    } else if (!_located) {
        [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(reportMissingLocation) object:nil];
        [self performSelector:@selector(reportMissingLocation) withObject:nil afterDelay:kSearchTime];
    }
}

@end
