#import "OGPlatformMaterial.h"

#import <math.h>

#import "OGPlatformGraphics.h"

static const CGFloat OGMaterialSpringFramesPerSecond = 60.0f;
static const CGFloat OGMaterialSpringRestThreshold = 0.002f;
static const NSTimeInterval OGMaterialSpringMaximumDuration = 1.5;

static const CGFloat OGMaterialSliderTrackHeight = 8.0f;
static const CGFloat OGMaterialSliderHandleHeight = 24.0f;
static const CGFloat OGMaterialSliderHandleWidth = 3.0f;
static const CGFloat OGMaterialSliderHandleGap = 6.0f;
static const CGFloat OGMaterialSliderInnerCornerRadius = 2.0f;
static const CGFloat OGMaterialSliderStopRadius = 2.0f;

static const CGFloat OGMaterialRingGap = 4.0f;
static const CGFloat OGMaterialRingTrackOpacity = 0.25f;

static const CGFloat OGMaterialLoadingShapeMinimumSide = 32.0f;
static const NSInteger OGMaterialLoadingShapePointCount = 72;
static const NSInteger OGMaterialLoadingShapeCount = 7;
static const CGFloat OGMaterialLoadingShapeScale = 0.80f;
static const NSTimeInterval OGMaterialLoadingMorphDuration = 0.65;
static const CGFloat OGMaterialLoadingRotationPerMorph = (CGFloat)(M_PI * 6.0 / 7.0);
static const NSTimeInterval OGMaterialRingCycleDuration = 1.35;
static const NSInteger OGMaterialRingCycleCount = 4;
static const CGFloat OGMaterialRingCycleRotation = 380.0f;
static const CGFloat OGMaterialRingSweep = 250.0f;
static const CGFloat OGMaterialRingMinimumSweep = 20.0f;
static NSString *const OGMaterialLoadingAnimationKey = @"materialLoading";

CGFloat OGPlatformSpringProgress(CGFloat time, CGFloat dampingRatio, CGFloat stiffness)
{
    CGFloat omega = (CGFloat)sqrt(stiffness);
    if (dampingRatio >= 1.0f)
        return 1.0f - (1.0f + omega * time) * (CGFloat)exp(-omega * time);
    CGFloat dampedOmega = omega * (CGFloat)sqrt(1.0f - dampingRatio * dampingRatio);
    CGFloat sineFactor = dampingRatio * omega / dampedOmega;
    return 1.0f - (CGFloat)exp(-dampingRatio * omega * time) * ((CGFloat)cos(dampedOmega * time) + sineFactor * (CGFloat)sin(dampedOmega * time));
}

NSTimeInterval OGPlatformSpringDuration(CGFloat dampingRatio, CGFloat stiffness)
{
    CGFloat omega = (CGFloat)sqrt(stiffness);
    NSTimeInterval duration = -log(OGMaterialSpringRestThreshold) / (MIN(dampingRatio, 1.0f) * omega);
    if (dampingRatio >= 1.0f)
        duration *= 1.5;
    return MIN(OGMaterialSpringMaximumDuration, duration);
}

void OGPlatformAnimateLayerWithSpring(CALayer *layer, NSString *keyPath, CGFloat fromValue, CGFloat toValue, CGFloat dampingRatio, CGFloat stiffness)
{
    NSTimeInterval duration = OGPlatformSpringDuration(dampingRatio, stiffness);
    NSInteger frameCount = MAX(2, (NSInteger)ceil(duration * OGMaterialSpringFramesPerSecond));
    NSMutableArray *values = [[NSMutableArray alloc] initWithCapacity:(NSUInteger)frameCount + 1];
    for (NSInteger frame = 0; frame < frameCount; frame++)
    {
        CGFloat progress = OGPlatformSpringProgress((CGFloat)(duration * frame / frameCount), dampingRatio, stiffness);
        [values addObject:[NSNumber numberWithFloat:(float)(fromValue + (toValue - fromValue) * progress)]];
    }
    [values addObject:[NSNumber numberWithFloat:(float)toValue]];

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [layer setValue:[NSNumber numberWithFloat:(float)toValue] forKeyPath:keyPath];
    [CATransaction commit];

    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.duration = duration;
    [layer addAnimation:animation forKey:keyPath];
}

static void OGMaterialFillTrackSegment(CGContextRef context, CGFloat minX, CGFloat maxX, CGFloat midY, CGFloat leftRadius, CGFloat rightRadius, UIColor *color)
{
    CGFloat width = maxX - minX;
    if (width < 0.5f)
        return;
    leftRadius = MIN(leftRadius, width * 0.5f);
    rightRadius = MIN(rightRadius, width * 0.5f);
    CGFloat minY = midY - OGMaterialSliderTrackHeight * 0.5f;
    CGFloat maxY = midY + OGMaterialSliderTrackHeight * 0.5f;
    CGContextSetFillColorWithColor(context, color.CGColor);
    CGContextBeginPath(context);
    CGContextMoveToPoint(context, minX + leftRadius, minY);
    CGContextAddArcToPoint(context, maxX, minY, maxX, midY, rightRadius);
    CGContextAddArcToPoint(context, maxX, maxY, maxX - rightRadius, maxY, rightRadius);
    CGContextAddArcToPoint(context, minX, maxY, minX, midY, leftRadius);
    CGContextAddArcToPoint(context, minX, minY, minX + leftRadius, minY, leftRadius);
    CGContextClosePath(context);
    CGContextFillPath(context);
}

void OGPlatformDrawMaterialSlider(CGContextRef context, CGRect trackRect, CGFloat handleX, BOOL pressed, NSInteger stopCount, UIColor *activeColor, UIColor *inactiveColor)
{
    CGFloat midY = CGRectGetMidY(trackRect);
    CGFloat minX = CGRectGetMinX(trackRect);
    CGFloat maxX = CGRectGetMaxX(trackRect);
    CGFloat handleWidth = pressed ? OGMaterialSliderHandleWidth * 0.5f : OGMaterialSliderHandleWidth;
    CGFloat activeMaxX = handleX - handleWidth * 0.5f - OGMaterialSliderHandleGap;
    CGFloat inactiveMinX = handleX + handleWidth * 0.5f + OGMaterialSliderHandleGap;
    CGFloat outerRadius = OGMaterialSliderTrackHeight * 0.5f;

    OGMaterialFillTrackSegment(context, minX, activeMaxX, midY, outerRadius, OGMaterialSliderInnerCornerRadius, activeColor);
    OGMaterialFillTrackSegment(context, inactiveMinX, maxX, midY, OGMaterialSliderInnerCornerRadius, outerRadius, inactiveColor);

    for (NSInteger index = 0; stopCount > 1 && index < stopCount; index++)
    {
        CGFloat x = MAX(minX + outerRadius, MIN(maxX - outerRadius, minX + (maxX - minX) * index / (stopCount - 1)));
        bool insideActive = x + OGMaterialSliderStopRadius <= activeMaxX;
        bool insideInactive = x - OGMaterialSliderStopRadius >= inactiveMinX;
        if (!insideActive && !insideInactive)
            continue;
        CGContextSetFillColorWithColor(context, (insideActive ? inactiveColor : activeColor).CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(x - OGMaterialSliderStopRadius, midY - OGMaterialSliderStopRadius, OGMaterialSliderStopRadius * 2.0f, OGMaterialSliderStopRadius * 2.0f));
    }

    CGContextSetFillColorWithColor(context, activeColor.CGColor);
    OGPlatformAddRoundedRectPath(context, CGRectMake(handleX - handleWidth * 0.5f, midY - OGMaterialSliderHandleHeight * 0.5f, handleWidth, OGMaterialSliderHandleHeight), handleWidth * 0.5f);
    CGContextFillPath(context);
}

static void OGMaterialStrokeArc(CGContextRef context, CGPoint center, CGFloat radius, CGFloat startAngle, CGFloat endAngle, UIColor *color)
{
    CGContextSetStrokeColorWithColor(context, color.CGColor);
    CGContextBeginPath(context);
    CGContextAddArc(context, center.x, center.y, radius, startAngle, endAngle, 0);
    CGContextStrokePath(context);
}

void OGPlatformDrawMaterialProgressRing(CGContextRef context, CGPoint center, CGFloat radius, CGFloat lineWidth, CGFloat progress, UIColor *color)
{
    CGFloat fullAngle = (CGFloat)(M_PI * 2.0);
    CGFloat startAngle = (CGFloat)-M_PI_2;
    CGFloat sweep = fullAngle * MAX(0.0f, MIN(1.0f, progress));
    CGFloat gapAngle = (OGMaterialRingGap + lineWidth) / MAX(1.0f, radius);
    UIColor *trackColor = [color colorWithAlphaComponent:CGColorGetAlpha(color.CGColor) * OGMaterialRingTrackOpacity];

    CGContextSetLineCap(context, kCGLineCapRound);
    CGContextSetLineWidth(context, lineWidth);
    if (sweep + gapAngle * 2.0f < fullAngle)
        OGMaterialStrokeArc(context, center, radius, startAngle + sweep + gapAngle, startAngle + fullAngle - gapAngle, trackColor);
    OGMaterialStrokeArc(context, center, radius, startAngle, startAngle + MAX(sweep, 0.01f), color);
}

static CGFloat OGMaterialPentagonRadius(CGFloat angle)
{
    CGFloat sector = (CGFloat)(M_PI * 2.0 / 5.0);
    CGFloat local = (CGFloat)fmod(angle + M_PI * 2.0, sector) - sector * 0.5f;
    CGFloat edge = (CGFloat)(cos(sector * 0.5f) / cos(local));
    return edge * 0.6f + 0.4f * 0.93f;
}

static CGFloat OGMaterialPillRadius(CGFloat angle)
{
    CGFloat halfHeight = 0.62f;
    CGFloat centerX = 1.0f - halfHeight;
    CGFloat cosine = (CGFloat)fabs(cos(angle));
    CGFloat sine = (CGFloat)fabs(sin(angle));
    if (sine > 0.0001f && halfHeight / sine * cosine <= centerX)
        return halfHeight / sine;
    return centerX * cosine + (CGFloat)sqrt(MAX(0.0f, halfHeight * halfHeight - centerX * centerX * sine * sine));
}

static CGFloat OGMaterialLoadingShapeRadius(NSInteger shape, CGFloat angle)
{
    switch (shape)
    {
        case 0:
            return 0.90f + 0.10f * (CGFloat)cos(10.0f * angle);
        case 1:
            return 0.94f + 0.06f * (CGFloat)cos(9.0f * angle);
        case 2:
            return OGMaterialPentagonRadius(angle);
        case 3:
            return OGMaterialPillRadius(angle);
        case 4:
            return 0.92f + 0.08f * (CGFloat)cos(8.0f * angle);
        case 5:
            return 0.88f + 0.12f * (CGFloat)cos(4.0f * angle);
        default:
        {
            CGFloat minorAxis = 0.7f;
            CGFloat sine = (CGFloat)sin(angle);
            CGFloat cosine = (CGFloat)cos(angle);
            return minorAxis / (CGFloat)sqrt(minorAxis * minorAxis * cosine * cosine + sine * sine);
        }
    }
}

static CGPathRef OGMaterialCreateLoadingShapePath(NSInteger shape, CGSize size)
{
    CGFloat radius = MIN(size.width, size.height) * 0.5f * OGMaterialLoadingShapeScale;
    CGMutablePathRef path = CGPathCreateMutable();
    for (NSInteger index = 0; index < OGMaterialLoadingShapePointCount; index++)
    {
        CGFloat angle = (CGFloat)(M_PI * 2.0 * index / OGMaterialLoadingShapePointCount);
        CGFloat pointRadius = radius * OGMaterialLoadingShapeRadius(shape, angle);
        CGFloat x = size.width * 0.5f + pointRadius * (CGFloat)cos(angle);
        CGFloat y = size.height * 0.5f + pointRadius * (CGFloat)sin(angle);
        if (index == 0)
            CGPathMoveToPoint(path, NULL, x, y);
        else
            CGPathAddLineToPoint(path, NULL, x, y);
    }
    CGPathCloseSubpath(path);
    return path;
}

CGPathRef OGPlatformCreateScallopedPath(CGRect rect)
{
    static const NSInteger petalCount = 9;
    static const NSInteger pointCount = 180;
    static const CGFloat petalDepth = 0.07f;
    CGFloat radius = MIN(rect.size.width, rect.size.height) * 0.5f;
    CGFloat centerX = CGRectGetMidX(rect);
    CGFloat centerY = CGRectGetMidY(rect);
    CGMutablePathRef path = CGPathCreateMutable();
    for (NSInteger index = 0; index < pointCount; index++)
    {
        CGFloat angle = (CGFloat)(M_PI * 2.0 * index / pointCount - M_PI_2);
        CGFloat pointRadius = radius * (1.0f - petalDepth * 0.5f * (1.0f - (CGFloat)cos(angle * petalCount)));
        CGFloat x = centerX + pointRadius * (CGFloat)cos(angle);
        CGFloat y = centerY + pointRadius * (CGFloat)sin(angle);
        if (index == 0)
            CGPathMoveToPoint(path, NULL, x, y);
        else
            CGPathAddLineToPoint(path, NULL, x, y);
    }
    CGPathCloseSubpath(path);
    return path;
}

void OGPlatformApplyScallopedMask(CALayer *layer)
{
    Class shapeLayerClass = NSClassFromString(@"CAShapeLayer");
    if (shapeLayerClass == Nil || layer.bounds.size.width < 1.0f)
        return;
    CAShapeLayer *mask = [layer.mask isKindOfClass:shapeLayerClass] ? (CAShapeLayer *)layer.mask : nil;
    if (mask != nil && CGRectEqualToRect(mask.frame, layer.bounds))
        return;
    if (mask == nil)
        mask = [[shapeLayerClass alloc] init];
    CGPathRef path = OGPlatformCreateScallopedPath(layer.bounds);
    mask.frame = layer.bounds;
    mask.path = path;
    CGPathRelease(path);
    layer.mask = mask;
}

void OGPlatformSetScallopedMaskRotating(CALayer *layer, BOOL rotating)
{
    static NSString *const animationKey = @"scallopedRotation";
    static const CFTimeInterval turnDuration = 20.0;
    CALayer *mask = layer.mask;
    if (!rotating)
    {
        [mask removeAnimationForKey:animationKey];
        return;
    }
    if (mask == nil || [mask animationForKey:animationKey] != nil)
        return;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    animation.fromValue = [NSNumber numberWithFloat:0.0f];
    animation.toValue = [NSNumber numberWithFloat:(float)(M_PI * 2.0)];
    animation.duration = turnDuration;
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = NO;
    [mask addAnimation:animation forKey:animationKey];
}

static BOOL OGMaterialLoadingUsesShapes(CGSize size)
{
    return MIN(size.width, size.height) >= OGMaterialLoadingShapeMinimumSide;
}

BOOL OGPlatformMaterialLoadingSupported(void)
{
    return [CAShapeLayer instancesRespondToSelector:NSSelectorFromString(@"setStrokeEnd:")];
}

void OGPlatformConfigureMaterialLoadingLayer(CAShapeLayer *layer, CGSize size, UIColor *color)
{
    if (size.width < 1.0f || size.height < 1.0f)
        return;
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    layer.bounds = CGRectMake(0.0f, 0.0f, size.width, size.height);
    CGPathRef path = NULL;
    if (OGMaterialLoadingUsesShapes(size))
    {
        path = OGMaterialCreateLoadingShapePath(0, size);
        layer.fillColor = color.CGColor;
        layer.strokeColor = NULL;
        layer.lineWidth = 0.0f;
    }
    else
    {
        CGFloat side = MIN(size.width, size.height);
        CGFloat lineWidth = MAX(1.5f, side * 0.1f);
        CGMutablePathRef ringPath = CGPathCreateMutable();
        CGPathAddArc(ringPath, NULL, size.width * 0.5f, size.height * 0.5f, (side - lineWidth) * 0.5f - 1.0f, (CGFloat)-M_PI_2, (CGFloat)(M_PI * 1.5), false);
        path = ringPath;
        layer.fillColor = NULL;
        layer.strokeColor = color.CGColor;
        layer.lineWidth = lineWidth;
        layer.lineCap = kCALineCapRound;
    }
    layer.path = path;
    CGPathRelease(path);
    [CATransaction commit];
}

static CAKeyframeAnimation *OGMaterialKeyframes(NSString *keyPath, NSArray *values, NSArray *keyTimes, NSArray *timingFunctions, NSTimeInterval duration)
{
    CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:keyPath];
    animation.values = values;
    animation.keyTimes = keyTimes;
    animation.timingFunctions = timingFunctions;
    animation.duration = duration;
    return animation;
}

static CAAnimation *OGMaterialShapeAnimation(CGSize size)
{
    NSMutableArray *paths = [[NSMutableArray alloc] init];
    NSMutableArray *angles = [[NSMutableArray alloc] init];
    NSMutableArray *keyTimes = [[NSMutableArray alloc] init];
    NSMutableArray *timingFunctions = [[NSMutableArray alloc] init];
    for (NSInteger index = 0; index <= OGMaterialLoadingShapeCount; index++)
    {
        CGPathRef path = OGMaterialCreateLoadingShapePath(index % OGMaterialLoadingShapeCount, size);
        [paths addObject:(__bridge id)path];
        CGPathRelease(path);
        [angles addObject:[NSNumber numberWithFloat:(float)(OGMaterialLoadingRotationPerMorph * index)]];
        [keyTimes addObject:[NSNumber numberWithFloat:(float)index / (float)OGMaterialLoadingShapeCount]];
        if (index < OGMaterialLoadingShapeCount)
            [timingFunctions addObject:[CAMediaTimingFunction functionWithControlPoints:0.3f :0.4f :0.1f :1.0f]];
    }
    NSTimeInterval duration = OGMaterialLoadingMorphDuration * OGMaterialLoadingShapeCount;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[
        OGMaterialKeyframes(@"path", paths, keyTimes, timingFunctions, duration),
        OGMaterialKeyframes(@"transform.rotation.z", angles, keyTimes, timingFunctions, duration)
    ];
    group.duration = duration;
    return group;
}

static CAAnimation *OGMaterialRingAnimation(void)
{
    NSMutableArray *angles = [[NSMutableArray alloc] init];
    NSMutableArray *angleTimes = [[NSMutableArray alloc] init];
    CGFloat degree = (CGFloat)(M_PI / 180.0);
    for (NSInteger cycle = 0; cycle < OGMaterialRingCycleCount; cycle++)
    {
        CGFloat start = (OGMaterialRingCycleRotation + OGMaterialRingSweep) * cycle * degree;
        [angles addObject:[NSNumber numberWithFloat:(float)start]];
        [angles addObject:[NSNumber numberWithFloat:(float)(start + OGMaterialRingCycleRotation * degree)]];
        [angleTimes addObject:[NSNumber numberWithFloat:(float)cycle / (float)OGMaterialRingCycleCount]];
        [angleTimes addObject:[NSNumber numberWithFloat:(float)(cycle + 1) / (float)OGMaterialRingCycleCount]];
    }

    CAMediaTimingFunction *linear = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionLinear];
    CAMediaTimingFunction *emphasized = [CAMediaTimingFunction functionWithControlPoints:0.4f :0.0f :0.2f :1.0f];
    NSNumber *minimum = [NSNumber numberWithFloat:OGMaterialRingMinimumSweep / 360.0f];
    NSNumber *maximum = [NSNumber numberWithFloat:(OGMaterialRingSweep + OGMaterialRingMinimumSweep) / 360.0f];
    NSNumber *collapsed = [NSNumber numberWithFloat:OGMaterialRingSweep / 360.0f];
    CAKeyframeAnimation *head = OGMaterialKeyframes(@"strokeEnd", @[minimum, maximum, maximum], @[@0.0f, @0.494f, @1.0f], @[emphasized, linear], OGMaterialRingCycleDuration);
    CAKeyframeAnimation *tail = OGMaterialKeyframes(@"strokeStart", @[@0.0f, @0.0f, collapsed, collapsed], @[@0.0f, @0.494f, @0.988f, @1.0f], @[linear, emphasized, linear], OGMaterialRingCycleDuration);
    head.repeatCount = OGMaterialRingCycleCount;
    tail.repeatCount = OGMaterialRingCycleCount;

    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[head, tail, OGMaterialKeyframes(@"transform.rotation.z", angles, angleTimes, nil, OGMaterialRingCycleDuration * OGMaterialRingCycleCount)];
    group.duration = OGMaterialRingCycleDuration * OGMaterialRingCycleCount;
    return group;
}

void OGPlatformSetMaterialLoadingAnimated(CAShapeLayer *layer, CGSize size, BOOL animated)
{
    [layer removeAnimationForKey:OGMaterialLoadingAnimationKey];
    if (!animated || size.width < 1.0f || size.height < 1.0f)
        return;
    CAAnimation *animation = OGMaterialLoadingUsesShapes(size) ? OGMaterialShapeAnimation(size) : OGMaterialRingAnimation();
    animation.repeatCount = HUGE_VALF;
    animation.removedOnCompletion = NO;
    [layer addAnimation:animation forKey:OGMaterialLoadingAnimationKey];
}
