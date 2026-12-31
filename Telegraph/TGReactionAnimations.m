#import "TGReactionAnimations.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

const CGFloat TGReactionSpringDamping = 88.0f;
const CGFloat TGReactionPanelSpringDamping = 104.0f;

static const CGFloat TGReactionSpringMass = 5.0f;
static const CGFloat TGReactionSpringStiffness = 900.0f;
static const CGFloat TGReactionSpringSettlingDecay = 6.9f;
static const NSUInteger TGReactionParabolaPointCount = 10;

id TGReactionInterpolatedValue(id from, id to, CGFloat progress)
{
    if ([from isKindOfClass:[NSNumber class]] && [to isKindOfClass:[NSNumber class]])
        return [NSNumber numberWithDouble:[from doubleValue] + ([to doubleValue] - [from doubleValue]) * progress];
    if (![from isKindOfClass:[NSValue class]] || ![to isKindOfClass:[NSValue class]])
        return nil;
    const char *type = [(NSValue *)from objCType];
    if (strcmp(type, @encode(CGPoint)) == 0)
    {
        CGPoint a = [from CGPointValue];
        CGPoint b = [to CGPointValue];
        return [NSValue valueWithCGPoint:CGPointMake(a.x + (b.x - a.x) * progress, a.y + (b.y - a.y) * progress)];
    }
    if (strcmp(type, @encode(CGRect)) == 0)
    {
        CGRect a = [from CGRectValue];
        CGRect b = [to CGRectValue];
        return [NSValue valueWithCGRect:CGRectMake(a.origin.x + (b.origin.x - a.origin.x) * progress, a.origin.y + (b.origin.y - a.origin.y) * progress, a.size.width + (b.size.width - a.size.width) * progress, a.size.height + (b.size.height - a.size.height) * progress)];
    }
    return nil;
}

static void TGReactionAddAnimation(CALayer *layer, CAPropertyAnimation *animation, NSString *key, NSTimeInterval delay)
{
    if (delay > 0.0)
    {
        animation.beginTime = [layer convertTime:CACurrentMediaTime() fromLayer:nil] + delay;
        animation.fillMode = kCAFillModeBackwards;
    }
    [layer addAnimation:animation forKey:key];
}

static CGFloat TGReactionSpringProgress(CGFloat ratio, CGFloat fraction)
{
    CGFloat decay = TGReactionSpringSettlingDecay * fraction;
    CGFloat remainder = (CGFloat)sqrt(1.0f - ratio * ratio);
    CGFloat phase = decay * remainder / ratio;
    return 1.0f - (CGFloat)exp(-decay) * ((CGFloat)cos(phase) + ratio / remainder * (CGFloat)sin(phase));
}

void TGReactionAnimateSpring(CALayer *layer, NSString *keyPath, id from, id to, CGFloat damping, NSTimeInterval duration, NSTimeInterval delay)
{
    if (layer == nil)
        return;
    CGFloat ratio = damping / (2.0f * (CGFloat)sqrt(TGReactionSpringStiffness * TGReactionSpringMass));
    NSUInteger count = MAX((NSUInteger)2, (NSUInteger)ceil(duration * 60.0) + 1);
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger index = 0; index < count; index++)
    {
        CGFloat progress = index == count - 1 ? 1.0f : TGReactionSpringProgress(ratio, (CGFloat)index / (CGFloat)(count - 1));
        [values addObject:TGReactionInterpolatedValue(from, to, progress)];
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.duration = duration;
    animation.calculationMode = kCAAnimationLinear;
    TGReactionAddAnimation(layer, animation, keyPath, delay);
}

void TGReactionAnimateCurve(CALayer *layer, NSString *keyPath, id from, id to, NSTimeInterval duration, NSTimeInterval delay, CAMediaTimingFunction *timing)
{
    if (layer == nil)
        return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = from;
    animation.toValue = to;
    animation.duration = duration;
    animation.timingFunction = timing ?: [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    TGReactionAddAnimation(layer, animation, keyPath, delay);
}

void TGReactionAnimateParabola(CALayer *layer, CGPoint from, CGPoint to, CGFloat elevation, NSTimeInterval duration)
{
    CGPoint middle = CGPointMake((from.x + to.x) / 2.0f, from.y - elevation);
    bool straight = fabs(from.x - to.x) < 5.0f;
    CGFloat denominator = (from.x - middle.x) * (from.x - to.x) * (middle.x - to.x);
    CGFloat a = 0.0f;
    CGFloat b = 0.0f;
    CGFloat c = 0.0f;
    if (!straight)
    {
        a = (to.x * (middle.y - from.y) + middle.x * (from.y - to.y) + from.x * (to.y - middle.y)) / denominator;
        b = (from.x * from.x * (middle.y - to.y) + to.x * to.x * (from.y - middle.y) + middle.x * middle.x * (to.y - from.y)) / denominator;
        c = (middle.x * middle.x * (to.x * from.y - from.x * to.y) + middle.x * (from.x * from.x * to.y - to.x * to.x * from.y) + from.x * to.x * (to.x - from.x) * middle.y) / denominator;
    }
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:TGReactionParabolaPointCount];
    for (NSUInteger index = 0; index < TGReactionParabolaPointCount; index++)
    {
        CGFloat progress = (CGFloat)index / (CGFloat)(TGReactionParabolaPointCount - 1);
        CGFloat x = from.x + (to.x - from.x) * progress;
        CGFloat y = straight ? from.y + (to.y - from.y) * progress : a * x * x + b * x + c;
        [values addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"position"];
    animation.values = values;
    animation.duration = duration;
    animation.calculationMode = kCAAnimationLinear;
    [layer addAnimation:animation forKey:@"position"];
}

CAMediaTimingFunction *TGReactionSpringTiming(void)
{
    return [CAMediaTimingFunction functionWithControlPoints:0.38f :0.7f :0.125f :1.0f];
}

UIViewAnimationOptions TGReactionSpringAnimationOptions(void)
{
    return UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction | (iosMajorVersion() >= 7 ? 7 << 16 : UIViewAnimationOptionCurveEaseOut);
}
