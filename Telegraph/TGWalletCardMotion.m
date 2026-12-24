#import "TGWalletCardMotion.h"
#import "../OnegramPlatform/OGPlatformDispatch.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#if __has_include(<CoreMotion/CoreMotion.h>)
#import <CoreMotion/CoreMotion.h>
#define TG_WALLET_CARD_HAS_CORE_MOTION 1
#else
#define TG_WALLET_CARD_HAS_CORE_MOTION 0
#endif

static const double TGWalletCardMotionInterval = 1.0 / 60.0;
static const double TGWalletCardAccelerometerFilter = 0.2;

#if TG_WALLET_CARD_HAS_CORE_MOTION
@interface TGWalletCardMotion ()
{
    NSInteger _clients;
    CMMotionManager *_manager;
    bool _usesDeviceMotion;
    bool _hasFiltered;
    double _filteredX;
    double _filteredY;
    double _filteredZ;
}
@end
#else
@interface TGWalletCardMotion () <UIAccelerometerDelegate>
{
    NSInteger _clients;
    UIAccelerometer *_accelerometer;
    id<UIAccelerometerDelegate> _previousDelegate;
    NSTimeInterval _previousInterval;
    bool _measuring;
    bool _hasFiltered;
    double _filteredX;
    double _filteredY;
    double _filteredZ;
}
@end
#endif

@implementation TGWalletCardMotion

+ (TGWalletCardMotion *)sharedMotion
{
    static TGWalletCardMotion *motion = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        motion = [[TGWalletCardMotion alloc] init];
    });
    return motion;
}

- (void)addClient
{
    _clients++;
    if (_clients == 1)
        [self start];
}

- (void)removeClient
{
    if (_clients <= 0)
        return;
    _clients--;
    if (_clients == 0)
        [self stop];
}

- (void)filterX:(double)x y:(double)y z:(double)z
{
    if (!_hasFiltered)
    {
        _filteredX = x;
        _filteredY = y;
        _filteredZ = z;
        _hasFiltered = true;
        return;
    }
    _filteredX += (x - _filteredX) * TGWalletCardAccelerometerFilter;
    _filteredY += (y - _filteredY) * TGWalletCardAccelerometerFilter;
    _filteredZ += (z - _filteredZ) * TGWalletCardAccelerometerFilter;
}

#if TG_WALLET_CARD_HAS_CORE_MOTION

- (void)start
{
    _hasFiltered = false;
    if (_manager == nil)
        _manager = [[NSClassFromString(@"CMMotionManager") alloc] init];
    if (_manager == nil)
        return;
    OGPlatformDiagnosticLog(@"[WalletPerf] motion start deviceMotionAvailable=%d accelerometerAvailable=%d", (int)_manager.deviceMotionAvailable, (int)_manager.accelerometerAvailable);
    if (_manager.deviceMotionAvailable)
    {
        _usesDeviceMotion = true;
        _manager.deviceMotionUpdateInterval = TGWalletCardMotionInterval;
        [_manager startDeviceMotionUpdates];
    }
    else if (_manager.accelerometerAvailable)
    {
        _usesDeviceMotion = false;
        _manager.accelerometerUpdateInterval = TGWalletCardMotionInterval;
        [_manager startAccelerometerUpdates];
    }
}

- (void)stop
{
    [_manager stopDeviceMotionUpdates];
    [_manager stopAccelerometerUpdates];
    _hasFiltered = false;
}

- (NSString *)sourceDescription
{
    if (_manager == nil)
        return @"coremotion-unavailable";
    if (_usesDeviceMotion)
        return [[NSString alloc] initWithFormat:@"devicemotion active=%d", (int)_manager.deviceMotionActive];
    return [[NSString alloc] initWithFormat:@"accelerometer active=%d", (int)_manager.accelerometerActive];
}

- (bool)gravityX:(double *)x y:(double *)y z:(double *)z
{
    if (_clients <= 0 || _manager == nil)
        return false;
    if (_usesDeviceMotion)
    {
        CMDeviceMotion *motion = _manager.deviceMotion;
        if (motion == nil)
            return false;
        CMAcceleration gravity = motion.gravity;
        *x = gravity.x;
        *y = gravity.y;
        *z = gravity.z;
        return true;
    }
    CMAccelerometerData *data = _manager.accelerometerData;
    if (data == nil)
        return false;
    CMAcceleration acceleration = data.acceleration;
    [self filterX:acceleration.x y:acceleration.y z:acceleration.z];
    *x = _filteredX;
    *y = _filteredY;
    *z = _filteredZ;
    return true;
}

#else

- (void)start
{
    _hasFiltered = false;
    _accelerometer = [UIAccelerometer sharedAccelerometer];
    if (_measuring)
        return;
    _previousDelegate = _accelerometer.delegate;
    _previousInterval = _accelerometer.updateInterval;
    _accelerometer.updateInterval = TGWalletCardMotionInterval;
    _accelerometer.delegate = self;
    _measuring = true;
}

- (void)stop
{
    if (_measuring && _accelerometer.delegate == self)
    {
        _accelerometer.updateInterval = _previousInterval;
        _accelerometer.delegate = _previousDelegate;
    }
    _previousDelegate = nil;
    _measuring = false;
    _hasFiltered = false;
}

- (NSString *)sourceDescription
{
    return [[NSString alloc] initWithFormat:@"uiaccelerometer measuring=%d", (int)_measuring];
}

- (void)accelerometer:(UIAccelerometer *)__unused accelerometer didAccelerate:(UIAcceleration *)acceleration
{
    [self filterX:acceleration.x y:acceleration.y z:acceleration.z];
}

- (bool)gravityX:(double *)x y:(double *)y z:(double *)z
{
    if (_clients <= 0 || !_hasFiltered)
        return false;
    *x = _filteredX;
    *y = _filteredY;
    *z = _filteredZ;
    return true;
}

#endif

@end
