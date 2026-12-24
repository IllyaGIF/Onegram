#import "TGOnegramCoreHealthMonitor.h"

#import "../submodules/LegacyComponents/SSignalKitCompat/SSignalKit.h"
#import "../submodules/MtProtoKit/MTProtoKit/MTProtoKit.h"
#import "../submodules/MtProtoKit/MTNetworkUsageManager.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../legacy/TelegraphKit/TGCommon.h"
#import <UIKit/UIKit.h>
#import "TGTelegramNetworking.h"
#import "TL/TLMetaScheme.h"

static NSString *TGOnegramCoreSheetRate(double bytesPerSecond)
{
    if (bytesPerSecond < 1024.0)
        return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramCore.Sheet.BytesPerSecond"), (int)(bytesPerSecond + 0.5)];
    if (bytesPerSecond < 1024.0 * 1024.0)
        return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramCore.Sheet.KilobytesPerSecond"), bytesPerSecond / 1024.0];
    return [[NSString alloc] initWithFormat:TGLocalized(@"OnegramCore.Sheet.MegabytesPerSecond"), bytesPerSecond / (1024.0 * 1024.0)];
}

static const NSTimeInterval TGOnegramCoreHealthTick = 1.0;
static const NSTimeInterval TGOnegramCoreHealthPingInterval = 4.0;
static const NSTimeInterval TGOnegramCoreHealthPingTimeout = 10.0;
static const NSUInteger TGOnegramCoreHealthSampleCount = 3;
static const int TGOnegramCoreHealthUsageKeyCount = 28;

@interface TGOnegramCoreHealthTimerTarget : NSObject

@property (nonatomic, weak) TGOnegramCoreHealthMonitor *monitor;

@end

@interface TGOnegramCoreHealthMonitor ()
{
    NSTimer *_timer;
    MTNetworkUsageManager *_usageManager;
    NSArray *_usageKeys;
    id<MTDisposable> _usageDisposable;
    id<SDisposable> _pingDisposable;
    CFAbsoluteTime _pingStartTime;
    CFAbsoluteTime _lastPingTime;
    NSMutableArray *_samples;
    int64_t _lastIncomingBytes;
    int64_t _lastOutgoingBytes;
    CFAbsoluteTime _lastUsageTime;
    NSUInteger _generation;
    bool _suspended;
    bool _running;
}

- (void)tick;

@end

@implementation TGOnegramCoreHealthTimerTarget

- (void)timerFired:(NSTimer *)__unused timer
{
    [_monitor tick];
}

@end

@implementation TGOnegramCoreHealthMonitor

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
        [center addObserver:self selector:@selector(suspendSampling:) name:UIApplicationWillResignActiveNotification object:nil];
        [center addObserver:self selector:@selector(resumeSampling:) name:UIApplicationDidBecomeActiveNotification object:nil];
        _samples = [[NSMutableArray alloc] init];
        _pingMilliseconds = -1;
        NSMutableArray *keys = [[NSMutableArray alloc] init];
        for (int key = 0; key < TGOnegramCoreHealthUsageKeyCount; key++)
            [keys addObject:@(key)];
        _usageKeys = keys;
    }
    return self;
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
    [_timer invalidate];
    [_pingDisposable dispose];
    [_usageDisposable dispose];
}

- (void)suspendSampling:(NSNotification *)notification
{
    if (!_running) return;
    [self stop];
    _suspended = true;
}

- (void)resumeSampling:(NSNotification *)notification
{
    if (_suspended) [self start];
}

- (NSString *)durationText
{
    if (!_metrics.session) return @"—";
    NSUInteger seconds = (NSUInteger)_metrics.duration;
    return [NSString stringWithFormat:@"%02lu:%02lu:%02lu", (unsigned long)(seconds / 3600),
        (unsigned long)(seconds / 60 % 60), (unsigned long)(seconds % 60)];
}

- (NSString *)downloadText { return TGOnegramCoreSheetRate(_incomingBytesPerSecond); }
- (NSString *)uploadText { return TGOnegramCoreSheetRate(_outgoingBytesPerSecond); }

- (NSString *)speedText
{
    return [NSString stringWithFormat:TGLocalized(@"OnegramCore.Sheet.Traffic"),
        self.downloadText, self.uploadText];
}

- (NSString *)volumeText
{
    return [NSString stringWithFormat:TGLocalized(@"OnegramCore.Sheet.Traffic"),
        [TGStringUtils stringForFileSize:_metrics.incoming], [TGStringUtils stringForFileSize:_metrics.outgoing]];
}

- (void)start
{
    if (_running)
        return;
    UIApplication *application = [UIApplication sharedApplication];
    _suspended = [application respondsToSelector:@selector(applicationState)] && application.applicationState != UIApplicationStateActive;
    if (_suspended) return;
    _running = true;
    _lastUsageTime = 0.0;
    TGOnegramCoreHealthTimerTarget *target = [[TGOnegramCoreHealthTimerTarget alloc] init];
    target.monitor = self;
    _timer = [NSTimer timerWithTimeInterval:TGOnegramCoreHealthTick target:target selector:@selector(timerFired:) userInfo:nil repeats:true];
    [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
    [self restart];
}

- (void)stop
{
    _suspended = false;
    ++_generation;
    if (!_running)
        return;
    _running = false;
    [_timer invalidate];
    _timer = nil;
    [_pingDisposable dispose];
    _pingDisposable = nil;
    [_usageDisposable dispose];
    _usageDisposable = nil;
    _usageManager = nil;
}

- (void)restart
{
    ++_generation;
    [_usageDisposable dispose];
    _usageDisposable = nil;
    _usageManager = nil;
    _lastUsageTime = 0;
    _incomingBytesPerSecond = _outgoingBytesPerSecond = 0;
    _metrics = (OGWarpMetrics){0};
    [_pingDisposable dispose];
    _pingDisposable = nil;
    [_samples removeAllObjects];
    _pingMilliseconds = -1;
    _health = TGOnegramCoreHealthChecking;
    _lastPingTime = 0.0;
    OGOnegramCoreMode mode = [OGOnegramCore sharedCore].mode;
    if (_running && OGCoreHasMetrics(mode)) {
        [self tick];
        return;
    }
    [self notify];
    if (_running && mode != OGOnegramCoreModeNone) {
        _usageManager = [[MTNetworkUsageManager alloc] initWithInfo:[[TGTelegramNetworking instance] dataUsageInfo]];
        [self sendPing];
    }
}

- (void)notify
{
    if ([OGOnegramCore sharedCore].mode == OGOnegramCoreModeTor) {
        _metrics.latency = _pingMilliseconds > 0 ? (NSUInteger)_pingMilliseconds : 0;
        _metrics.waiting = _health == TGOnegramCoreHealthNoResponse;
    }
    if (_updated != nil)
        _updated();
}

- (void)tick
{
    if (!_running)
        return;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    OGOnegramCore *core = [OGOnegramCore sharedCore];
    if (core.mode == OGOnegramCoreModeNone) return;
    if (OGCoreHasMetrics(core.mode)) {
        OGWarpMetrics sample = [core connectionMetrics];
        CFAbsoluteTime sampleTime = sample.sampleTime ? sample.sampleTime : now;
        double elapsed = sampleTime - _lastUsageTime;
        if (sample.session && sample.session == _metrics.session && elapsed > 0 && elapsed < 5 &&
            sample.incoming >= _metrics.incoming && sample.outgoing >= _metrics.outgoing) {
            _incomingBytesPerSecond = (sample.incoming - _metrics.incoming) / elapsed;
            _outgoingBytesPerSecond = (sample.outgoing - _metrics.outgoing) / elapsed;
        } else if (elapsed != 0 || !sample.session || sample.session != _metrics.session || now - sampleTime > 5.0) {
            _incomingBytesPerSecond = _outgoingBytesPerSecond = 0;
        }
        _lastUsageTime = sampleTime;
        if (core.mode == OGOnegramCoreModeWARP) {
            _metrics = sample;
            _pingMilliseconds = sample.latency ? (NSInteger)sample.latency : -1;
            _health = sample.waiting ? TGOnegramCoreHealthNoResponse :
                !sample.latency ? TGOnegramCoreHealthChecking :
                sample.latency < 250 ? TGOnegramCoreHealthGood :
                sample.latency < 700 ? TGOnegramCoreHealthFair : TGOnegramCoreHealthPoor;
            [self notify];
            return;
        }
        if (sample.session != _metrics.session) {
            ++_generation;
            [_pingDisposable dispose];
            _pingDisposable = nil;
            [_samples removeAllObjects];
            _lastPingTime = 0;
            _pingMilliseconds = -1;
            _health = TGOnegramCoreHealthChecking;
        }
        _metrics = sample;
        [self notify];
        if (!sample.session) return;
    }
    if (_pingDisposable != nil)
    {
        if (now - _pingStartTime > TGOnegramCoreHealthPingTimeout)
        {
            [_pingDisposable dispose];
            _pingDisposable = nil;
            [_samples removeAllObjects];
            _pingMilliseconds = -1;
            _health = TGOnegramCoreHealthNoResponse;
            _lastPingTime = now;
            [self notify];
        }
    }
    else if (now - _lastPingTime >= TGOnegramCoreHealthPingInterval)
    {
        [self sendPing];
    }
    if (core.mode != OGOnegramCoreModeTor) [self sampleUsage];
}

- (void)sendPing
{
    _pingStartTime = CFAbsoluteTimeGetCurrent();
    NSUInteger generation = _generation;
    __weak TGOnegramCoreHealthMonitor *weakSelf = self;
    _pingDisposable = [[[[TGTelegramNetworking instance] requestSignal:[[TLRPChelp_getNearestDc$help_getNearestDc alloc] init]] deliverOn:[SQueue mainQueue]] startWithNext:nil error:^(__unused id error)
    {
        __strong TGOnegramCoreHealthMonitor *strongSelf = weakSelf;
        if (strongSelf && generation == strongSelf->_generation) [strongSelf pingFinished:false];
    } completed:^
    {
        __strong TGOnegramCoreHealthMonitor *strongSelf = weakSelf;
        if (strongSelf && generation == strongSelf->_generation) [strongSelf pingFinished:true];
    }];
}

- (void)pingFinished:(bool)success
{
    if (_pingDisposable == nil)
        return;
    _pingDisposable = nil;
    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    _lastPingTime = now;
    if (!success)
    {
        [_samples removeAllObjects];
        _pingMilliseconds = -1;
        _health = TGOnegramCoreHealthNoResponse;
        [self notify];
        return;
    }

    [_samples addObject:@((now - _pingStartTime) * 1000.0)];
    while (_samples.count > TGOnegramCoreHealthSampleCount)
        [_samples removeObjectAtIndex:0];
    NSArray *sorted = [_samples sortedArrayUsingSelector:@selector(compare:)];
    double median = [sorted[sorted.count / 2] doubleValue];
    _pingMilliseconds = (NSInteger)(median + 0.5);
    if (median < 250.0)
        _health = TGOnegramCoreHealthGood;
    else if (median < 700.0)
        _health = TGOnegramCoreHealthFair;
    else
        _health = TGOnegramCoreHealthPoor;
    [self notify];
}

- (void)sampleUsage
{
    if (_usageManager == nil || _usageDisposable != nil)
        return;
    NSUInteger generation = _generation;
    __weak TGOnegramCoreHealthMonitor *weakSelf = self;
    _usageDisposable = [[_usageManager currentStatsForKeys:_usageKeys] startWithNext:^(NSDictionary *stats)
    {
        TGDispatchOnMainThread(^
        {
            __strong TGOnegramCoreHealthMonitor *strongSelf = weakSelf;
            if (strongSelf && generation == strongSelf->_generation) [strongSelf usageSampled:stats];
        });
    }];
}

- (void)usageSampled:(NSDictionary *)stats
{
    _usageDisposable = nil;
    if (![stats isKindOfClass:[NSDictionary class]])
        return;
    int64_t incoming = 0;
    int64_t outgoing = 0;
    for (NSNumber *key in stats)
    {
        int64_t value = [stats[key] longLongValue];
        if ([key intValue] % 2 == 0)
            incoming += value;
        else
            outgoing += value;
    }

    CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
    if (_lastUsageTime > 0.0 && now > _lastUsageTime && incoming >= _lastIncomingBytes && outgoing >= _lastOutgoingBytes)
    {
        double elapsed = now - _lastUsageTime;
        double incomingRate = (double)(incoming - _lastIncomingBytes) / elapsed;
        double outgoingRate = (double)(outgoing - _lastOutgoingBytes) / elapsed;
        _incomingBytesPerSecond = _incomingBytesPerSecond * 0.4 + incomingRate * 0.6;
        _outgoingBytesPerSecond = _outgoingBytesPerSecond * 0.4 + outgoingRate * 0.6;
        [self notify];
    }
    _lastIncomingBytes = incoming;
    _lastOutgoingBytes = outgoing;
    _lastUsageTime = now;
}

@end
