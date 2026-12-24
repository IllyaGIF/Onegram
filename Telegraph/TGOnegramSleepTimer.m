#import "TGOnegramSleepTimer.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGTelegraph.h"
#import "TGMusicPlayer.h"

@interface TGOnegramSleepTimer ()
{
    NSTimer *_timer;
    CFAbsoluteTime _fireTime;
    bool _untilEndOfTrack;
}

@end

@implementation TGOnegramSleepTimer

+ (TGOnegramSleepTimer *)instance
{
    static TGOnegramSleepTimer *instance = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        instance = [[TGOnegramSleepTimer alloc] init];
    });
    return instance;
}

- (void)invalidateTimer
{
    NSTimer *timer = nil;
    @synchronized (self)
    {
        timer = _timer;
        _timer = nil;
        _fireTime = 0.0;
    }
    if (timer != nil)
    {
        TGDispatchOnMainThread(^
        {
            [timer invalidate];
        });
    }
}

- (void)startWithDuration:(NSTimeInterval)duration
{
    [self cancel];
    if (duration <= 0.0)
        return;
    NSTimer *timer = [NSTimer timerWithTimeInterval:duration target:self selector:@selector(timerFired:) userInfo:nil repeats:false];
    @synchronized (self)
    {
        _timer = timer;
        _fireTime = CFAbsoluteTimeGetCurrent() + duration;
    }
    TGDispatchOnMainThread(^
    {
        [[NSRunLoop mainRunLoop] addTimer:timer forMode:NSRunLoopCommonModes];
    });
}

- (void)startUntilEndOfTrack
{
    [self invalidateTimer];
    @synchronized (self)
    {
        _untilEndOfTrack = true;
    }
}

- (void)timerFired:(NSTimer *)timer
{
    @synchronized (self)
    {
        if (_timer != timer)
            return;
        _timer = nil;
        _fireTime = 0.0;
    }
    [TGTelegraphInstance.musicPlayer controlPause];
}

- (void)cancel
{
    [self invalidateTimer];
    @synchronized (self)
    {
        _untilEndOfTrack = false;
    }
}

- (bool)isScheduled
{
    @synchronized (self)
    {
        return _timer != nil || _untilEndOfTrack;
    }
}

- (bool)isUntilEndOfTrack
{
    @synchronized (self)
    {
        return _untilEndOfTrack;
    }
}

- (NSTimeInterval)remainingTime
{
    @synchronized (self)
    {
        if (_timer == nil)
            return 0.0;
        return MAX(0.0, _fireTime - CFAbsoluteTimeGetCurrent());
    }
}

- (bool)consumeEndOfTrack
{
    @synchronized (self)
    {
        if (!_untilEndOfTrack)
            return false;
        _untilEndOfTrack = false;
        return true;
    }
}

@end
