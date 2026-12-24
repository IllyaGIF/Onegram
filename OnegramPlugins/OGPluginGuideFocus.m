#import "OGPlugins.h"

#if OG_PLUGINS_AVAILABLE

#import <UIKit/UIKit.h>
#import <QuartzCore/QuartzCore.h>
#import <math.h>

@interface OGPluginGuideFocus : NSObject

+ (NSDictionary *)rectForIdentifier:(NSString *)identifier;
+ (BOOL)highlightIdentifier:(NSString *)identifier;
+ (void)clear;

@end

@implementation OGPluginGuideFocus

static UIView *OGGuideOverlay;

+ (UIView *)matchIdentifier:(NSString *)identifier inView:(UIView *)root
{
    if (root == nil || root.hidden || root.alpha < 0.05f)
        return nil;
    if ([NSStringFromClass([root class]) isEqualToString:@"OGOnegramSDKSheetOverlay"])
        return nil;
    NSString *accessibility = [root respondsToSelector:@selector(accessibilityIdentifier)] ? [root accessibilityIdentifier] : nil;
    if ([accessibility isEqualToString:identifier])
        return root;
    if ([root isKindOfClass:[UILabel class]] && [[(UILabel *)root text] isEqualToString:identifier])
        return root;
    if ([root isKindOfClass:[UIButton class]] && [[(UIButton *)root titleForState:UIControlStateNormal] isEqualToString:identifier])
        return root;
    for (UIView *child in [[root subviews] reverseObjectEnumerator])
    {
        UIView *match = [self matchIdentifier:identifier inView:child];
        if (match != nil)
            return match;
    }
    return nil;
}

+ (NSDictionary *)rectForIdentifier:(NSString *)identifier
{
    if (![NSThread isMainThread] || ![identifier isKindOfClass:[NSString class]] || identifier.length == 0 || identifier.length > 128)
        return nil;
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    if (window == nil)
        return nil;
    UIView *target = nil;
    for (UIView *child in [[window subviews] reverseObjectEnumerator])
    {
        if (child == OGGuideOverlay)
            continue;
        target = [self matchIdentifier:identifier inView:child];
        if (target != nil)
            break;
    }
    if (target == nil || target.window != window)
        return nil;
    CGRect rect = [target convertRect:target.bounds toView:window];
    CGRect clipped = CGRectIntersection(rect, window.bounds);
    if (CGRectIsNull(clipped) || CGRectIsEmpty(clipped))
        return nil;
    return @{ @"x": @(clipped.origin.x), @"y": @(clipped.origin.y),
              @"width": @(clipped.size.width), @"height": @(clipped.size.height) };
}

+ (BOOL)highlightIdentifier:(NSString *)identifier
{
    if (![NSThread isMainThread])
        return NO;
    NSDictionary *values = [self rectForIdentifier:identifier];
    [self clear];
    if (values == nil)
        return NO;
    UIWindow *window = [[UIApplication sharedApplication] keyWindow];
    UIView *overlay = [[UIView alloc] initWithFrame:window.bounds];
    overlay.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    overlay.userInteractionEnabled = NO;
    overlay.backgroundColor = [UIColor clearColor];
    CGRect target = CGRectMake([values[@"x"] floatValue], [values[@"y"] floatValue],
                               [values[@"width"] floatValue], [values[@"height"] floatValue]);
    CGRect hole = CGRectInset(target, -5.0f, -5.0f);
    UIBezierPath *mask = [UIBezierPath bezierPathWithRect:overlay.bounds];
    [mask appendPath:[UIBezierPath bezierPathWithRoundedRect:hole cornerRadius:12.0f]];
    CAShapeLayer *dimmer = [CAShapeLayer layer];
    dimmer.frame = overlay.bounds;
    dimmer.path = mask.CGPath;
    dimmer.fillRule = kCAFillRuleEvenOdd;
    dimmer.fillColor = [UIColor colorWithWhite:0.0f alpha:0.48f].CGColor;
    [overlay.layer addSublayer:dimmer];
    CAShapeLayer *ring = [CAShapeLayer layer];
    ring.path = [UIBezierPath bezierPathWithRoundedRect:hole cornerRadius:12.0f].CGPath;
    ring.fillColor = [UIColor clearColor].CGColor;
    ring.strokeColor = [UIColor colorWithRed:1.0f green:0.80f blue:0.37f alpha:1.0f].CGColor;
    ring.lineWidth = 3.0f;
    [overlay.layer addSublayer:ring];
    CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
    pulse.fromValue = @(0.45f);
    pulse.toValue = @(1.0f);
    pulse.duration = 0.7;
    pulse.autoreverses = YES;
    pulse.repeatCount = HUGE_VALF;
    [ring addAnimation:pulse forKey:@"guidePulse"];
    [window addSubview:overlay];
    OGGuideOverlay = overlay;
    return YES;
}

+ (void)clear
{
    if (![NSThread isMainThread])
        return;
    [OGGuideOverlay removeFromSuperview];
    OGGuideOverlay = nil;
}

@end

#endif
