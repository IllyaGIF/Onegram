#import "OGPlatformInterfaceScale.h"

#import "OGPlatformVersion.h"

#import <math.h>

static NSString *const OGInterfaceScaleDefaultsKey = @"Onegram.Interface.ScalePercent";
static const NSInteger OGInterfaceScaleMinimum = 80;
static const NSInteger OGInterfaceScaleMaximum = 140;

NSInteger OGInterfaceScaleMinimumPercent(void)
{
    return OGInterfaceScaleMinimum;
}

NSInteger OGInterfaceScaleMaximumPercent(void)
{
    return OGInterfaceScaleMaximum;
}

static NSInteger OGInterfaceScaleClampedPercent(NSInteger percent)
{
    if (percent <= 0)
        return 100;
    return MAX(OGInterfaceScaleMinimum, MIN(OGInterfaceScaleMaximum, percent));
}

NSInteger OGInterfaceScaleStoredPercent(void)
{
    id value = [[NSUserDefaults standardUserDefaults] objectForKey:OGInterfaceScaleDefaultsKey];
    return OGInterfaceScaleClampedPercent([value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 100);
}

void OGInterfaceScaleSetStoredPercent(NSInteger percent)
{
    NSInteger clamped = OGInterfaceScaleClampedPercent(percent);
    if (clamped == 100)
        [[NSUserDefaults standardUserDefaults] removeObjectForKey:OGInterfaceScaleDefaultsKey];
    else
        [[NSUserDefaults standardUserDefaults] setObject:@(clamped) forKey:OGInterfaceScaleDefaultsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

NSInteger OGInterfaceScalePercent(void)
{
    static NSInteger percent = 0;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        percent = OGInterfaceScaleStoredPercent();
    });
    return percent;
}

CGFloat OGInterfaceScale(void)
{
    return (CGFloat)OGInterfaceScalePercent() / 100.0f;
}

CGFloat OGInterfaceMetric(CGFloat points)
{
    if (OGInterfaceScalePercent() == 100)
        return points;
    CGFloat screenScale = MAX((CGFloat)1.0f, OGPlatformScreenScale());
    return (CGFloat)(floor(points * OGInterfaceScale() * screenScale) / screenScale);
}

CGFloat OGInterfaceFontSize(CGFloat size)
{
    if (OGInterfaceScalePercent() == 100)
        return size;
    return (CGFloat)(round(size * OGInterfaceScale() * 2.0f) / 2.0f);
}

CGSize OGInterfaceScaledSize(CGSize size)
{
    return CGSizeMake(OGInterfaceMetric(size.width), OGInterfaceMetric(size.height));
}

UIEdgeInsets OGInterfaceScaledInsets(UIEdgeInsets insets)
{
    return UIEdgeInsetsMake(OGInterfaceMetric(insets.top), OGInterfaceMetric(insets.left), OGInterfaceMetric(insets.bottom), OGInterfaceMetric(insets.right));
}
