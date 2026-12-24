#import "TGOnegramPowerSaving.h"

#import <UIKit/UIKit.h>

#import "TGOnegramSettings.h"

static const CFAbsoluteTime TGOnegramPowerSavingCacheDuration = 20.0;

@implementation TGOnegramPowerSaving

static bool TGOnegramPowerSavingCachedActive = false;
static CFAbsoluteTime TGOnegramPowerSavingCacheTime = 0.0;

+ (id)lock
{
    static NSObject *lock = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        lock = [[NSObject alloc] init];
    });
    return lock;
}

+ (UIDevice *)monitoredDevice
{
    UIDevice *device = [UIDevice currentDevice];
    if (!device.batteryMonitoringEnabled)
        device.batteryMonitoringEnabled = true;
    return device;
}

+ (NSInteger)batteryPercent
{
    float level = [self monitoredDevice].batteryLevel;
    return level < 0.0f ? -1 : (NSInteger)(level * 100.0f + 0.5f);
}

+ (bool)evaluate
{
    NSInteger mode = [TGOnegramSettings integerForKey:TGOnegramSettingPowerSavingMode];
    if (mode == TGOnegramPowerSavingModeAlways)
        return true;
    if (mode != TGOnegramPowerSavingModeAutomatic)
        return false;

    NSProcessInfo *processInfo = [NSProcessInfo processInfo];
    if ([processInfo respondsToSelector:NSSelectorFromString(@"isLowPowerModeEnabled")] && [[processInfo valueForKey:@"lowPowerModeEnabled"] boolValue])
        return true;

    UIDevice *device = [self monitoredDevice];
    UIDeviceBatteryState state = device.batteryState;
    if (state == UIDeviceBatteryStateCharging || state == UIDeviceBatteryStateFull)
        return false;
    NSInteger percent = [self batteryPercent];
    return percent >= 0 && percent <= [TGOnegramSettings integerForKey:TGOnegramSettingPowerSavingThreshold];
}

+ (bool)isActive
{
    @synchronized ([self lock])
    {
        CFAbsoluteTime now = CFAbsoluteTimeGetCurrent();
        if (TGOnegramPowerSavingCacheTime == 0.0 || now - TGOnegramPowerSavingCacheTime > TGOnegramPowerSavingCacheDuration || now < TGOnegramPowerSavingCacheTime)
        {
            TGOnegramPowerSavingCachedActive = [self evaluate];
            TGOnegramPowerSavingCacheTime = now;
        }
        return TGOnegramPowerSavingCachedActive;
    }
}

+ (void)invalidate
{
    @synchronized ([self lock])
    {
        TGOnegramPowerSavingCacheTime = 0.0;
    }
}

+ (bool)restricts:(TGOnegramPowerSavingOption)option
{
    if (![self isActive])
        return false;
    switch (option)
    {
        case TGOnegramPowerSavingOptionStickers:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingStickers];
        case TGOnegramPowerSavingOptionEmoji:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingEmoji];
        case TGOnegramPowerSavingOptionGifs:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingGifs];
        case TGOnegramPowerSavingOptionEffects:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingEffects];
        case TGOnegramPowerSavingOptionFrameRate:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingFrameRate];
        case TGOnegramPowerSavingOptionAutoDownload:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingAutoDownload];
        case TGOnegramPowerSavingOptionCalls:
            return [TGOnegramSettings boolForKey:TGOnegramSettingPowerSavingCalls];
    }
    return false;
}

@end
