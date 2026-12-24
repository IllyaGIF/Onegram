#import "OGCurrentAnimation.h"

#import <math.h>
#import <string.h>

#import "../../OnegramPlatform/OGPlatformVersion.h"

typedef struct {
    CGFloat mass;
    CGFloat stiffness;
    CGFloat damping;
    CGFloat initialVelocity;
    NSTimeInterval springDuration;
    BOOL allowsOverdamping;
} OGCurrentSpringParameters;

typedef struct {
    CGFloat x1;
    CGFloat y1;
    CGFloat x2;
    CGFloat y2;
} OGCurrentBezier;

static const OGCurrentBezier OGCurrentSpringBezier = { 0.380f, 0.700f, 0.125f, 1.000f };
static const OGCurrentBezier OGCurrentEaseInOutBezier = { 0.42f, 0.0f, 0.58f, 1.0f };
static const OGCurrentBezier OGCurrentDampedSpringBezier = { 0.158f, 0.058f, 0.067f, 1.154f };
static const NSTimeInterval OGCurrentSystemSpringDuration = 0.3832;
static const CGFloat OGCurrentKeyframesPerSecond = 60.0f;

static BOOL OGCurrentSpringParametersForDuration(NSTimeInterval duration, OGCurrentSpringParameters *parameters)
{
    BOOL systemSpring = OGPlatformSystemVersionAtLeast(26.0f);
    if (systemSpring && (fabs(duration - OGCurrentSystemSpringDuration) <= 0.0001 || duration == 0.5))
    {
        parameters->mass = 1.0f;
        parameters->stiffness = 555.027f;
        parameters->damping = 47.118f;
        parameters->initialVelocity = 0.0f;
        parameters->springDuration = duration;
        parameters->allowsOverdamping = NO;
        return YES;
    }
    if (duration == 0.5)
    {
        parameters->mass = 3.0f;
        parameters->stiffness = 1000.0f;
        parameters->damping = 500.0f;
        parameters->initialVelocity = 0.0f;
        parameters->springDuration = 0.5;
        parameters->allowsOverdamping = NO;
        return YES;
    }
    return NO;
}

static CGFloat OGCurrentSpringProgressAtTime(const OGCurrentSpringParameters *parameters, CGFloat time)
{
    CGFloat omega = (CGFloat)sqrt(parameters->stiffness / parameters->mass);
    CGFloat zeta = parameters->damping / (2.0f * (CGFloat)sqrt(parameters->stiffness * parameters->mass));
    if (!parameters->allowsOverdamping && zeta > 1.0f)
        zeta = 1.0f;
    CGFloat initialSlope = -parameters->initialVelocity;
    CGFloat displacement;
    if (zeta < 1.0f - 0.000001f)
    {
        CGFloat dampedOmega = omega * (CGFloat)sqrt(1.0f - zeta * zeta);
        CGFloat sineFactor = (zeta * omega + initialSlope) / dampedOmega;
        displacement = (CGFloat)exp(-zeta * omega * time) * ((CGFloat)cos(dampedOmega * time) + sineFactor * (CGFloat)sin(dampedOmega * time));
    }
    else if (zeta > 1.0f + 0.000001f)
    {
        CGFloat root = (CGFloat)sqrt(zeta * zeta - 1.0f);
        CGFloat slowRate = -omega * (zeta - root);
        CGFloat fastRate = -omega * (zeta + root);
        CGFloat fastWeight = (initialSlope - slowRate) / (fastRate - slowRate);
        displacement = (1.0f - fastWeight) * (CGFloat)exp(slowRate * time) + fastWeight * (CGFloat)exp(fastRate * time);
    }
    else
    {
        displacement = (1.0f + (omega + initialSlope) * time) * (CGFloat)exp(-omega * time);
    }
    return 1.0f - displacement;
}

static CGFloat OGCurrentBezierCoordinate(CGFloat first, CGFloat second, CGFloat parameter)
{
    CGFloat inverse = 1.0f - parameter;
    return 3.0f * inverse * inverse * parameter * first + 3.0f * inverse * parameter * parameter * second + parameter * parameter * parameter;
}

static CGFloat OGCurrentBezierProgress(OGCurrentBezier bezier, CGFloat fraction)
{
    if (fraction <= 0.0f)
        return 0.0f;
    if (fraction >= 1.0f)
        return 1.0f;
    CGFloat lower = 0.0f;
    CGFloat upper = 1.0f;
    CGFloat parameter = fraction;
    for (int iteration = 0; iteration < 40; iteration++)
    {
        CGFloat x = OGCurrentBezierCoordinate(bezier.x1, bezier.x2, parameter);
        if (fabs(x - fraction) < 0.00001f)
            break;
        if (x < fraction)
            lower = parameter;
        else
            upper = parameter;
        parameter = (lower + upper) * 0.5f;
    }
    return OGCurrentBezierCoordinate(bezier.y1, bezier.y2, parameter);
}

static CAMediaTimingFunction *OGCurrentTimingFunctionForBezier(OGCurrentBezier bezier)
{
    return [CAMediaTimingFunction functionWithControlPoints:(float)bezier.x1 :(float)bezier.y1 :(float)bezier.x2 :(float)bezier.y2];
}

CAMediaTimingFunction *OGCurrentSpringTimingFunction(void)
{
    return OGCurrentTimingFunctionForBezier(OGCurrentSpringBezier);
}

CGFloat OGCurrentCurveProgress(OGCurrentCurve curve, NSTimeInterval duration, CGFloat fraction)
{
    CGFloat clamped = MAX(0.0f, MIN(1.0f, fraction));
    switch (curve)
    {
        case OGCurrentCurveLinear:
            return clamped;
        case OGCurrentCurveEaseInOut:
            return OGCurrentBezierProgress(OGCurrentEaseInOutBezier, clamped);
        case OGCurrentCurveSpring:
        {
            OGCurrentSpringParameters parameters;
            if (OGCurrentSpringParametersForDuration(duration, &parameters))
                return OGCurrentSpringProgressAtTime(&parameters, clamped * (CGFloat)parameters.springDuration);
            return OGCurrentBezierProgress(OGCurrentSpringBezier, clamped);
        }
    }
    return clamped;
}

static BOOL OGCurrentValueHasType(id value, const char *type)
{
    return [value isKindOfClass:[NSValue class]] && strcmp([(NSValue *)value objCType], type) == 0;
}

static BOOL OGCurrentIsColor(id value)
{
    return value != nil && CFGetTypeID((__bridge CFTypeRef)value) == CGColorGetTypeID();
}

static BOOL OGCurrentColorComponents(CGColorRef color, CGFloat components[4])
{
    CGColorSpaceModel model = CGColorSpaceGetModel(CGColorGetColorSpace(color));
    const CGFloat *source = CGColorGetComponents(color);
    if (model == kCGColorSpaceModelMonochrome && CGColorGetNumberOfComponents(color) == 2)
    {
        components[0] = source[0];
        components[1] = source[0];
        components[2] = source[0];
        components[3] = source[1];
        return YES;
    }
    if (model == kCGColorSpaceModelRGB && CGColorGetNumberOfComponents(color) == 4)
    {
        memcpy(components, source, sizeof(CGFloat) * 4);
        return YES;
    }
    return NO;
}

static CGFloat OGCurrentMix(CGFloat from, CGFloat to, CGFloat progress)
{
    return from + (to - from) * progress;
}

static BOOL OGCurrentDecomposeAffine(CATransform3D transform, CGFloat result[5])
{
    if (!CATransform3DIsAffine(transform))
        return NO;
    CGAffineTransform affine = CATransform3DGetAffineTransform(transform);
    CGFloat scaleX = (CGFloat)sqrt(affine.a * affine.a + affine.b * affine.b);
    CGFloat determinant = affine.a * affine.d - affine.b * affine.c;
    CGFloat scaleY = scaleX > 0.0f ? determinant / scaleX : (CGFloat)sqrt(affine.c * affine.c + affine.d * affine.d);
    result[0] = affine.tx;
    result[1] = affine.ty;
    result[2] = scaleX;
    result[3] = scaleY;
    result[4] = (CGFloat)atan2(affine.b, affine.a);
    return YES;
}

static id OGCurrentInterpolatedValue(id fromValue, id toValue, CGFloat progress)
{
    if ([fromValue isKindOfClass:[NSNumber class]] && [toValue isKindOfClass:[NSNumber class]] && ![fromValue isKindOfClass:[NSDecimalNumber class]])
        return [NSNumber numberWithDouble:OGCurrentMix((CGFloat)[fromValue doubleValue], (CGFloat)[toValue doubleValue], progress)];
    if (OGCurrentValueHasType(fromValue, @encode(CGPoint)) && OGCurrentValueHasType(toValue, @encode(CGPoint)))
    {
        CGPoint from = [fromValue CGPointValue];
        CGPoint to = [toValue CGPointValue];
        return [NSValue valueWithCGPoint:CGPointMake(OGCurrentMix(from.x, to.x, progress), OGCurrentMix(from.y, to.y, progress))];
    }
    if (OGCurrentValueHasType(fromValue, @encode(CGSize)) && OGCurrentValueHasType(toValue, @encode(CGSize)))
    {
        CGSize from = [fromValue CGSizeValue];
        CGSize to = [toValue CGSizeValue];
        return [NSValue valueWithCGSize:CGSizeMake(OGCurrentMix(from.width, to.width, progress), OGCurrentMix(from.height, to.height, progress))];
    }
    if (OGCurrentValueHasType(fromValue, @encode(CGRect)) && OGCurrentValueHasType(toValue, @encode(CGRect)))
    {
        CGRect from = [fromValue CGRectValue];
        CGRect to = [toValue CGRectValue];
        return [NSValue valueWithCGRect:CGRectMake(OGCurrentMix(from.origin.x, to.origin.x, progress), OGCurrentMix(from.origin.y, to.origin.y, progress), OGCurrentMix(from.size.width, to.size.width, progress), OGCurrentMix(from.size.height, to.size.height, progress))];
    }
    if (OGCurrentValueHasType(fromValue, @encode(CATransform3D)) && OGCurrentValueHasType(toValue, @encode(CATransform3D)))
    {
        CATransform3D from = [fromValue CATransform3DValue];
        CATransform3D to = [toValue CATransform3DValue];
        CGFloat fromParts[5];
        CGFloat toParts[5];
        if (OGCurrentDecomposeAffine(from, fromParts) && OGCurrentDecomposeAffine(to, toParts))
        {
            CGFloat angleDelta = toParts[4] - fromParts[4];
            if (angleDelta > (CGFloat)M_PI)
                angleDelta -= 2.0f * (CGFloat)M_PI;
            else if (angleDelta < -(CGFloat)M_PI)
                angleDelta += 2.0f * (CGFloat)M_PI;
            CGAffineTransform affine = CGAffineTransformMakeTranslation(OGCurrentMix(fromParts[0], toParts[0], progress), OGCurrentMix(fromParts[1], toParts[1], progress));
            affine = CGAffineTransformRotate(affine, fromParts[4] + angleDelta * progress);
            affine = CGAffineTransformScale(affine, OGCurrentMix(fromParts[2], toParts[2], progress), OGCurrentMix(fromParts[3], toParts[3], progress));
            return [NSValue valueWithCATransform3D:CATransform3DMakeAffineTransform(affine)];
        }
        CGFloat *fromElements = (CGFloat *)&from;
        CGFloat *toElements = (CGFloat *)&to;
        CATransform3D result;
        CGFloat *resultElements = (CGFloat *)&result;
        for (int index = 0; index < 16; index++)
            resultElements[index] = OGCurrentMix(fromElements[index], toElements[index], progress);
        return [NSValue valueWithCATransform3D:result];
    }
    if (OGCurrentIsColor(fromValue) && OGCurrentIsColor(toValue))
    {
        CGFloat from[4];
        CGFloat to[4];
        if (OGCurrentColorComponents((__bridge CGColorRef)fromValue, from) && OGCurrentColorComponents((__bridge CGColorRef)toValue, to))
        {
            UIColor *color = [UIColor colorWithRed:OGCurrentMix(from[0], to[0], progress) green:OGCurrentMix(from[1], to[1], progress) blue:OGCurrentMix(from[2], to[2], progress) alpha:OGCurrentMix(from[3], to[3], progress)];
            return (__bridge id)color.CGColor;
        }
    }
    return nil;
}

static CAAnimation *OGCurrentKeyframeSpringAnimation(NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, const OGCurrentSpringParameters *parameters)
{
    NSUInteger count = MAX((NSUInteger)2, (NSUInteger)ceil(parameters->springDuration * OGCurrentKeyframesPerSecond) + 1);
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:count];
    NSMutableArray *keyTimes = [[NSMutableArray alloc] initWithCapacity:count];
    for (NSUInteger index = 0; index < count; index++)
    {
        CGFloat fraction = (CGFloat)index / (CGFloat)(count - 1);
        CGFloat progress = OGCurrentSpringProgressAtTime(parameters, fraction * (CGFloat)parameters->springDuration);
        id value = OGCurrentInterpolatedValue(fromValue, toValue, progress);
        if (value == nil)
            return nil;
        [values addObject:value];
        [keyTimes addObject:[NSNumber numberWithFloat:(float)fraction]];
    }
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.keyTimes = keyTimes;
    animation.calculationMode = kCAAnimationLinear;
    animation.duration = duration;
    return animation;
}

static CAAnimation *OGCurrentSystemSpringAnimation(NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, const OGCurrentSpringParameters *parameters)
{
    Class springClass = NSClassFromString(@"CASpringAnimation");
    if (springClass == Nil)
        return nil;
    CABasicAnimation *animation = [springClass animationWithKeyPath:keyPath];
    [animation setValue:[NSNumber numberWithDouble:parameters->mass] forKey:@"mass"];
    [animation setValue:[NSNumber numberWithDouble:parameters->stiffness] forKey:@"stiffness"];
    [animation setValue:[NSNumber numberWithDouble:parameters->damping] forKey:@"damping"];
    [animation setValue:[NSNumber numberWithDouble:parameters->initialVelocity] forKey:@"initialVelocity"];
    if (!parameters->allowsOverdamping && [animation respondsToSelector:NSSelectorFromString(@"setAllowsOverdamping:")])
        [animation setValue:[NSNumber numberWithBool:NO] forKey:@"allowsOverdamping"];
    animation.fromValue = fromValue;
    animation.toValue = toValue;
    animation.duration = parameters->springDuration;
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    animation.speed = (float)(parameters->springDuration / duration);
    return animation;
}

CAAnimation *OGCurrentMakeAnimation(NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, OGCurrentCurve curve, BOOL additive)
{
    CAAnimation *result = nil;
    OGCurrentSpringParameters parameters;
    if (curve == OGCurrentCurveSpring && duration > 0.0 && OGCurrentSpringParametersForDuration(duration, &parameters))
    {
        result = OGCurrentSystemSpringAnimation(keyPath, fromValue, toValue, duration, &parameters);
        if (result == nil)
            result = OGCurrentKeyframeSpringAnimation(keyPath, fromValue, toValue, duration, &parameters);
        if (result == nil)
        {
            CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
            animation.fromValue = fromValue;
            animation.toValue = toValue;
            animation.duration = duration;
            animation.timingFunction = OGCurrentTimingFunctionForBezier(OGCurrentDampedSpringBezier);
            result = animation;
        }
    }
    else
    {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
        animation.fromValue = fromValue;
        animation.toValue = toValue;
        animation.duration = duration;
        switch (curve)
        {
            case OGCurrentCurveLinear:
                animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
                break;
            case OGCurrentCurveEaseInOut:
                animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
                break;
            case OGCurrentCurveSpring:
                animation.timingFunction = OGCurrentSpringTimingFunction();
                break;
        }
        result = animation;
    }
    if ([result isKindOfClass:[CAPropertyAnimation class]])
        ((CAPropertyAnimation *)result).additive = additive;
    result.fillMode = kCAFillModeForwards;
    result.removedOnCompletion = YES;
    return result;
}

@interface OGCurrentAnimationCompletion : NSObject
{
    void (^_completion)(BOOL finished);
}

- (instancetype)initWithCompletion:(void (^)(BOOL finished))completion;

@end

@implementation OGCurrentAnimationCompletion

- (instancetype)initWithCompletion:(void (^)(BOOL finished))completion
{
    self = [super init];
    if (self != nil)
        _completion = [completion copy];
    return self;
}

- (void)animationDidStop:(CAAnimation *)__unused animation finished:(BOOL)finished
{
    void (^completion)(BOOL) = _completion;
    _completion = nil;
    if (completion != nil)
        completion(finished);
}

@end

void OGCurrentAnimateLayer(CALayer *layer, NSString *keyPath, id fromValue, id toValue, NSTimeInterval duration, OGCurrentCurve curve, BOOL additive, void (^completion)(BOOL finished))
{
    CAAnimation *animation = OGCurrentMakeAnimation(keyPath, fromValue, toValue, duration, curve, additive);
    if (completion != nil)
        animation.delegate = (id)[[OGCurrentAnimationCompletion alloc] initWithCompletion:completion];
    [layer addAnimation:animation forKey:additive ? nil : keyPath];
}

void OGCurrentTransitionLayerValue(CALayer *layer, NSString *keyPath, id toValue, NSTimeInterval duration, OGCurrentCurve curve, void (^completion)(BOOL finished))
{
    CALayer *presentationLayer = (CALayer *)layer.presentationLayer;
    id fromValue = [(presentationLayer != nil ? presentationLayer : layer) valueForKeyPath:keyPath];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [layer setValue:toValue forKeyPath:keyPath];
    [CATransaction commit];
    if (duration <= 0.0 || fromValue == nil || [fromValue isEqual:toValue])
    {
        if (completion != nil)
            completion(YES);
        return;
    }
    OGCurrentAnimateLayer(layer, keyPath, fromValue, toValue, duration, curve, NO, completion);
}
