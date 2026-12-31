#import "MHMotionSource.h"

#import <CoreMotion/CoreMotion.h>

#include <dlfcn.h>
#include <math.h>

using mh::device::SensorKind;
using mh::device::SensorReport;

namespace {

constexpr double kGravity = 9.80665;

Class motionManagerClass()
{
    static Class found = [] {
        dlopen("/System/Library/Frameworks/CoreMotion.framework/CoreMotion", RTLD_LAZY);
        return NSClassFromString(@"CMMotionManager");
    }();
    return found;
}

bool offersFrame(CMAttitudeReferenceFrame frame)
{
    return [motionManagerClass() respondsToSelector:@selector(availableAttitudeReferenceFrames)]
        && [motionManagerClass() availableAttitudeReferenceFrames] & frame;
}

float highestFrequency(const mh::device::SensorDemand& demand)
{
    float highest = 0;
    for (const float frequency : demand.frequencies)
        highest = mh::max(highest, frequency);
    return highest;
}

bool wants(const mh::device::SensorDemand& demand, SensorKind kind)
{
    return demand.frequencies[static_cast<mh::u32>(kind)] > 0;
}

SensorReport reportAt(NSTimeInterval time)
{
    SensorReport report;
    report.microseconds = static_cast<mh::u64>(time * 1000000);
    return report;
}

void setAcceleration(SensorReport& report, SensorKind kind, double x, double y, double z)
{
    report.set(kind, -x * kGravity, -y * kGravity, -z * kGravity);
}

}

@interface MHMotionSource ()
- (uint8_t)supportedKinds;
- (void)receiveMotion:(CMDeviceMotion*)motion;
- (void)deliver:(SensorReport&)report;
@end

@implementation MHMotionSource

- (id)initWithHandler:(void (^)(const SensorReport&))handler
{
    self = [super init];
    if (!self)
        return nil;
    _handler = [handler copy];
    return self;
}

- (void)dealloc
{
    [self stop];
    [_manager release];
    [_handler release];
    [super dealloc];
}

- (uint8_t)supportedKinds
{
    uint8_t kinds = 0;
    if ([_manager isAccelerometerAvailable])
        kinds |= SensorReport::bit(SensorKind::Accelerometer);
    if ([_manager isGyroAvailable])
        kinds |= SensorReport::bit(SensorKind::Gyroscope);
    if (![_manager isDeviceMotionAvailable])
        return kinds;
    kinds |= SensorReport::bit(SensorKind::LinearAcceleration) | SensorReport::bit(SensorKind::Gravity) | SensorReport::bit(SensorKind::RelativeOrientation);
    if (offersFrame(CMAttitudeReferenceFrameXMagneticNorthZVertical))
        kinds |= SensorReport::bit(SensorKind::AbsoluteOrientation);
    if (offersFrame(CMAttitudeReferenceFrameXArbitraryCorrectedZVertical) && [_manager isMagnetometerAvailable])
        kinds |= SensorReport::bit(SensorKind::Magnetometer);
    return kinds;
}

- (void)deliver:(SensorReport&)report
{
    report.supported = [self supportedKinds];
    _handler(report);
}

- (void)setDemand:(const mh::device::SensorDemand&)demand
{
    if (demand.isEmpty()) {
        [self stop];
        return;
    }
    if (!_manager)
        _manager = [[motionManagerClass() alloc] init];
    const uint8_t supported = [self supportedKinds];
    const bool fused = [_manager isDeviceMotionAvailable]
        && (wants(demand, SensorKind::LinearAcceleration) || wants(demand, SensorKind::Gravity) || wants(demand, SensorKind::Magnetometer)
            || wants(demand, SensorKind::RelativeOrientation) || wants(demand, SensorKind::AbsoluteOrientation));
    int frame = 0;
    if (fused && supported & SensorReport::bit(SensorKind::AbsoluteOrientation) && wants(demand, SensorKind::AbsoluteOrientation))
        frame = CMAttitudeReferenceFrameXMagneticNorthZVertical;
    else if (fused && supported & SensorReport::bit(SensorKind::Magnetometer) && wants(demand, SensorKind::Magnetometer))
        frame = CMAttitudeReferenceFrameXArbitraryCorrectedZVertical;
    if (_running && (fused != _fused || frame != _frame)) {
        [self stop];
    }
    const bool restarting = !_running;
    _running = YES;
    _fused = fused;
    _frame = frame;
    const NSTimeInterval interval = 1.0 / highestFrequency(demand);
    NSOperationQueue* queue = [NSOperationQueue mainQueue];
    const NSUInteger session = _session;
    __block MHMotionSource* source = self;
    if (fused) {
        [_manager setDeviceMotionUpdateInterval:interval];
        CMDeviceMotionHandler receive = ^(CMDeviceMotion* motion, NSError*) {
            if (motion && source->_session == session)
                [source receiveMotion:motion];
        };
        if (restarting && frame)
            [_manager startDeviceMotionUpdatesUsingReferenceFrame:static_cast<CMAttitudeReferenceFrame>(frame) toQueue:queue withHandler:receive];
        else if (restarting)
            [_manager startDeviceMotionUpdatesToQueue:queue withHandler:receive];
    } else {
        const bool measuresAcceleration = wants(demand, SensorKind::Accelerometer) && supported & SensorReport::bit(SensorKind::Accelerometer);
        const bool measuresRotation = wants(demand, SensorKind::Gyroscope) && supported & SensorReport::bit(SensorKind::Gyroscope);
        if (measuresAcceleration) {
            [_manager setAccelerometerUpdateInterval:interval];
            if (![_manager isAccelerometerActive]) {
                [_manager startAccelerometerUpdatesToQueue:queue withHandler:^(CMAccelerometerData* data, NSError*) {
                    if (!data || source->_session != session)
                        return;
                    SensorReport report = reportAt(data.timestamp);
                    setAcceleration(report, SensorKind::Accelerometer, data.acceleration.x, data.acceleration.y, data.acceleration.z);
                    [source deliver:report];
                }];
            }
        } else {
            [_manager stopAccelerometerUpdates];
        }
        if (measuresRotation) {
            [_manager setGyroUpdateInterval:interval];
            if (![_manager isGyroActive]) {
                [_manager startGyroUpdatesToQueue:queue withHandler:^(CMGyroData* data, NSError*) {
                    if (!data || source->_session != session)
                        return;
                    SensorReport report = reportAt(data.timestamp);
                    report.set(SensorKind::Gyroscope, data.rotationRate.x, data.rotationRate.y, data.rotationRate.z);
                    [source deliver:report];
                }];
            }
        } else {
            [_manager stopGyroUpdates];
        }
    }
    SensorReport report;
    [self deliver:report];
}

- (void)receiveMotion:(CMDeviceMotion*)motion
{
    SensorReport report = reportAt(motion.timestamp);
    const CMAcceleration gravity = motion.gravity;
    const CMAcceleration user = motion.userAcceleration;
    setAcceleration(report, SensorKind::Accelerometer, gravity.x + user.x, gravity.y + user.y, gravity.z + user.z);
    setAcceleration(report, SensorKind::LinearAcceleration, user.x, user.y, user.z);
    setAcceleration(report, SensorKind::Gravity, gravity.x, gravity.y, gravity.z);
    report.set(SensorKind::Gyroscope, motion.rotationRate.x, motion.rotationRate.y, motion.rotationRate.z);
    const CMQuaternion turn = motion.attitude.quaternion;
    report.set(SensorKind::RelativeOrientation, turn.x, turn.y, turn.z, turn.w);
    if (_frame) {
        const CMCalibratedMagneticField field = motion.magneticField;
        if (field.accuracy != CMMagneticFieldCalibrationAccuracyUncalibrated)
            report.set(SensorKind::Magnetometer, field.field.x, field.field.y, field.field.z);
    }
    if (_frame == CMAttitudeReferenceFrameXMagneticNorthZVertical) {
        report.set(SensorKind::AbsoluteOrientation, (turn.x - turn.y) * M_SQRT1_2, (turn.x + turn.y) * M_SQRT1_2,
            (turn.z + turn.w) * M_SQRT1_2, (turn.w - turn.z) * M_SQRT1_2);
    }
    [self deliver:report];
}

- (void)stop
{
    ++_session;
    _running = NO;
    if (!_manager)
        return;
    if (_fused)
        [_manager stopDeviceMotionUpdates];
    [_manager stopAccelerometerUpdates];
    [_manager stopGyroUpdates];
}

@end
