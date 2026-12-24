#import "TGVoiceChatActionButton.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGVoiceBlobView.h"
#import "TGVoiceChatAnimationView.h"
#import "TGPresentation.h"

static const CGFloat TGVoiceChatActionButtonSide = 112.0f;
static const CGFloat TGVoiceChatActionAreaSide = 300.0f;
static const CGFloat TGVoiceChatActionBlobSide = 190.0f;
static const CGFloat TGVoiceChatGradientImageScale = 2.6f;

typedef NS_ENUM(int32_t, TGVoiceChatBackgroundState) {
    TGVoiceChatBackgroundStateNone = -1,
    TGVoiceChatBackgroundStateConnecting = 0,
    TGVoiceChatBackgroundStateDisabled = 1,
    TGVoiceChatBackgroundStateBlobMuted = 2,
    TGVoiceChatBackgroundStateBlobActive = 3
};

typedef NS_ENUM(int32_t, TGVoiceChatGradientType) {
    TGVoiceChatGradientTypeSpeaking = 0,
    TGVoiceChatGradientTypeActive = 1,
    TGVoiceChatGradientTypeConnecting = 2,
    TGVoiceChatGradientTypeMuted = 3
};

typedef NS_ENUM(int32_t, TGVoiceChatIconState) {
    TGVoiceChatIconStateNone = -1,
    TGVoiceChatIconStateEmpty = 0,
    TGVoiceChatIconStateStart = 1,
    TGVoiceChatIconStateSubscribe = 2,
    TGVoiceChatIconStateUnsubscribe = 3,
    TGVoiceChatIconStateUnmute = 4,
    TGVoiceChatIconStateMute = 5,
    TGVoiceChatIconStateHand = 6
};

static CGFloat TGVoiceChatProgressLineWidth(void)
{
    return 3.0f + TGScreenPixel;
}

static CGFloat TGVoiceChatRandom(CGFloat from, CGFloat to)
{
    return from + (to - from) * ((CGFloat)arc4random_uniform(1000) / 1000.0f);
}

static UIImage *TGVoiceChatRadialImage(NSArray *colors, NSArray *locations, CGFloat pixelSide, CGFloat radiusFraction)
{
    CGSize size = CGSizeMake(pixelSide, pixelSide);
    UIGraphicsBeginImageContextWithOptions(size, false, 1.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    NSMutableArray *cgColors = [[NSMutableArray alloc] init];
    for (UIColor *color in colors)
        [cgColors addObject:(__bridge id)color.CGColor];
    CGFloat cgLocations[8];
    for (NSUInteger i = 0; i < locations.count && i < 8; i++)
        cgLocations[i] = (CGFloat)[locations[i] doubleValue];
    CGGradientRef gradient = CGGradientCreateWithColors(colorSpace, (__bridge CFArrayRef)cgColors, cgLocations);
    CGPoint center = CGPointMake(pixelSide / 2.0f, pixelSide / 2.0f);
    CGContextDrawRadialGradient(context, gradient, center, 0.0f, center, pixelSide * radiusFraction, kCGGradientDrawsAfterEndLocation);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(colorSpace);
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    return image;
}

static UIColor *TGVoiceChatAccentShade(CGFloat factor, CGFloat whiteMix)
{
    UIColor *accent = TGPresentation.current.pallete.accentColor ?: UIColorRGB(0x007fff);
    CGColorRef color = accent.CGColor;
    size_t count = CGColorGetNumberOfComponents(color);
    const CGFloat *components = CGColorGetComponents(color);
    CGFloat rgb[3] = {0.10f, 0.46f, 0.84f};
    if (components != NULL && count == 4)
    {
        CGFloat luminance = components[0] * 0.2126f + components[1] * 0.7152f + components[2] * 0.0722f;
        if (luminance > 0.15f && luminance < 0.72f)
            for (int i = 0; i < 3; i++) rgb[i] = components[i];
    }
    for (int i = 0; i < 3; i++)
        rgb[i] = (rgb[i] + (1.0f - rgb[i]) * whiteMix) * factor;
    return [UIColor colorWithRed:rgb[0] green:rgb[1] blue:rgb[2] alpha:1.0f];
}

static CGPathRef TGVoiceChatCreateOvalPath(CGRect rect) CF_RETURNS_RETAINED;

static CGPathRef TGVoiceChatCreateOvalPath(CGRect rect)
{
    CGMutablePathRef path = CGPathCreateMutable();
    CGPathAddEllipseInRect(path, NULL, rect);
    return path;
}

@interface TGVoiceChatAnimationCompletion : NSObject

- (instancetype)initWithCompletion:(void (^)(bool finished))completion;

@end

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 100000
@interface TGVoiceChatAnimationCompletion () <CAAnimationDelegate>

@end
#endif

@implementation TGVoiceChatAnimationCompletion
{
    void (^_completion)(bool);
}

- (instancetype)initWithCompletion:(void (^)(bool finished))completion
{
    self = [super init];
    if (self != nil)
        _completion = [completion copy];
    return self;
}

- (void)animationDidStop:(CAAnimation *)__unused animation finished:(BOOL)finished
{
    void (^completion)(bool) = _completion;
    _completion = nil;
    if (completion != nil)
        completion(finished);
}

@end

@interface TGVoiceChatActionButton ()
{
    CAShapeLayer *_backgroundCircleLayer;
    CAShapeLayer *_foregroundCircleLayer;
    CAShapeLayer *_growingForegroundCircleLayer;
    CALayer *_foregroundLayer;
    CALayer *_gradientLayer;
    CALayer *_maskLayer;
    CALayer *_maskGlowLayer;
    CAShapeLayer *_maskProgressLayer;
    CAShapeLayer *_maskCircleLayer;
    TGVoiceBlobView *_maskBlobView;

    TGVoiceChatAnimationView *_iconView;
    UILabel *_titleLabel;
    UILabel *_subtitleLabel;

    TGVoiceChatBackgroundState _backgroundState;
    TGVoiceChatBackgroundState _transition;
    bool _hasBackgroundState;
    bool _isActive;
    bool _animatingDisappearance;
    bool _disableGlowAnimations;
    bool _inHierarchy;
    int32_t _animationGeneration;
    CGPoint _gradientStartPoint;
    TGVoiceChatGradientType _gradientType;

    TGVoiceChatIconState _iconState;
    TGVoiceChatIconState _previousIconState;

    CGSize _previousSize;
}

@end

@implementation TGVoiceChatActionButton

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.backgroundColor = [UIColor clearColor];
        _backgroundState = TGVoiceChatBackgroundStateConnecting;
        _transition = TGVoiceChatBackgroundStateNone;
        _iconState = TGVoiceChatIconStateMute;
        _previousIconState = TGVoiceChatIconStateNone;
        _gradientStartPoint = CGPointMake(1.0f, 0.0f);
        _gradientType = TGVoiceChatGradientTypeActive;

        UIColor *greyColor = UIColorRGB(0x2c2c2e);
        CGFloat lineWidth = TGVoiceChatProgressLineWidth();

        _backgroundCircleLayer = [[CAShapeLayer alloc] init];
        _backgroundCircleLayer.fillColor = greyColor.CGColor;
        CGPathRef circlePath = TGVoiceChatCreateOvalPath(CGRectMake(0.0f, 0.0f, TGVoiceChatActionButtonSide, TGVoiceChatActionButtonSide));
        _backgroundCircleLayer.path = circlePath;
        CGPathRelease(circlePath);
        [self.layer addSublayer:_backgroundCircleLayer];

        _foregroundLayer = [[CALayer alloc] init];
        [self.layer addSublayer:_foregroundLayer];

        CGPathRef smallerCirclePath = TGVoiceChatCreateOvalPath(CGRectMake(0.0f, 0.0f, TGVoiceChatActionButtonSide - lineWidth, TGVoiceChatActionButtonSide - lineWidth));
        _foregroundCircleLayer = [[CAShapeLayer alloc] init];
        _foregroundCircleLayer.fillColor = greyColor.CGColor;
        _foregroundCircleLayer.path = smallerCirclePath;
        _foregroundCircleLayer.transform = CATransform3DMakeScale(0.0001f, 0.0001f, 1.0f);
        _foregroundCircleLayer.hidden = true;
        [self.layer addSublayer:_foregroundCircleLayer];

        _growingForegroundCircleLayer = [[CAShapeLayer alloc] init];
        _growingForegroundCircleLayer.fillColor = greyColor.CGColor;
        _growingForegroundCircleLayer.path = smallerCirclePath;
        _growingForegroundCircleLayer.hidden = true;
        [self.layer addSublayer:_growingForegroundCircleLayer];
        CGPathRelease(smallerCirclePath);

        _gradientLayer = [self createGradientLayerWithType:TGVoiceChatGradientTypeActive];
        [_foregroundLayer addSublayer:_gradientLayer];

        _maskLayer = [[CALayer alloc] init];
        _foregroundLayer.mask = _maskLayer;

        _maskGlowLayer = [[CALayer alloc] init];
        _maskGlowLayer.contents = (__bridge id)TGVoiceChatRadialImage(@[[UIColor colorWithWhite:1.0f alpha:0.4f], [UIColor colorWithWhite:1.0f alpha:0.0f]], @[@0.0, @1.0], 128.0f, 0.5f).CGImage;
        _maskGlowLayer.transform = CATransform3DMakeScale(0.3f, 0.3f, 1.0f);
        _maskGlowLayer.hidden = true;
        [_maskLayer addSublayer:_maskGlowLayer];

        _maskProgressLayer = [[CAShapeLayer alloc] init];
        _maskProgressLayer.strokeColor = [UIColor whiteColor].CGColor;
        _maskProgressLayer.fillColor = [UIColor clearColor].CGColor;
        _maskProgressLayer.lineWidth = lineWidth;
        _maskProgressLayer.lineCap = kCALineCapRound;
        CGMutablePathRef progressPath = CGPathCreateMutable();
        CGPathAddArc(progressPath, NULL, (TGVoiceChatActionButtonSide + 6.0f) / 2.0f, (TGVoiceChatActionButtonSide + 6.0f) / 2.0f, TGVoiceChatActionButtonSide / 2.0f, 0.0f, (CGFloat)(M_PI * 2.0), false);
        _maskProgressLayer.path = progressPath;
        CGPathRelease(progressPath);
        [_maskLayer addSublayer:_maskProgressLayer];

        _maskBlobView = [[TGVoiceBlobView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, TGVoiceChatActionBlobSide, TGVoiceChatActionBlobSide) maxLevel:1.5f smallBlobRange:TGVoiceBlobRangeMake(0.0f, 0.0f) mediumBlobRange:TGVoiceBlobRangeMake(0.69f, 0.87f) bigBlobRange:TGVoiceBlobRangeMake(0.71f, 1.0f) mediumAlpha:0.5f bigAlpha:0.21f];
        [_maskBlobView setColor:[UIColor whiteColor] animated:false];
        _maskBlobView.hidden = true;
        __weak TGVoiceChatActionButton *weakSelf = self;
        _maskBlobView.scaleUpdated = ^(CGFloat level)
        {
            __strong TGVoiceChatActionButton *strongSelf = weakSelf;
            if (strongSelf != nil)
                [strongSelf updateGlowScale:strongSelf->_isActive ? @(level) : nil];
        };
        [_maskLayer addSublayer:_maskBlobView.layer];

        _maskCircleLayer = [[CAShapeLayer alloc] init];
        _maskCircleLayer.fillColor = [UIColor whiteColor].CGColor;
        _maskCircleLayer.hidden = true;
        [_maskLayer addSublayer:_maskCircleLayer];

        _iconView = [[TGVoiceChatAnimationView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, 100.0f, 100.0f)];
        [self addSubview:_iconView];

        _titleLabel = [[UILabel alloc] init];
        _titleLabel.backgroundColor = [UIColor clearColor];
        _titleLabel.textColor = [UIColor whiteColor];
        _titleLabel.font = TGSystemFontOfSize(15.0f);
        _titleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_titleLabel];

        _subtitleLabel = [[UILabel alloc] init];
        _subtitleLabel.backgroundColor = [UIColor clearColor];
        _subtitleLabel.textColor = [UIColor whiteColor];
        _subtitleLabel.font = TGSystemFontOfSize(13.0f);
        _subtitleLabel.textAlignment = NSTextAlignmentCenter;
        [self addSubview:_subtitleLabel];
    }
    return self;
}

#pragma mark - Gradient

- (NSArray *)colorsForGradientType:(TGVoiceChatGradientType)type
{
    switch (type)
    {
        case TGVoiceChatGradientTypeSpeaking:
            return @[UIColorRGB(0x00a0b9), UIColorRGB(0x33c659), UIColorRGB(0x33c659)];
        case TGVoiceChatGradientTypeMuted:
            return @[UIColorRGB(0xef436c), UIColorRGB(0x3252ef), UIColorRGB(0x3252ef)];
        default:
            return @[TGVoiceChatAccentShade(1.0f, 0.3f), TGVoiceChatAccentShade(1.0f, 0.0f), TGVoiceChatAccentShade(1.0f, 0.0f)];
    }
}

- (UIImage *)gradientImageForType:(TGVoiceChatGradientType)type
{
    static NSMutableDictionary *cache = nil;
    if (cache == nil)
        cache = [[NSMutableDictionary alloc] init];
    TGVoiceChatGradientType resolvedType = type == TGVoiceChatGradientTypeConnecting ? TGVoiceChatGradientTypeActive : type;
    id key = resolvedType == TGVoiceChatGradientTypeActive ? @[@(resolvedType), TGVoiceChatAccentShade(1.0f, 0.0f)] : @(resolvedType);
    UIImage *image = cache[key];
    if (image == nil)
    {
        image = TGVoiceChatRadialImage([self colorsForGradientType:type], @[@0.0, @0.55, @1.0], 156.0f, 0.8f / TGVoiceChatGradientImageScale);
        cache[key] = image;
    }
    return image;
}

- (CALayer *)createGradientLayerWithType:(TGVoiceChatGradientType)type
{
    CALayer *layer = [[CALayer alloc] init];
    layer.contents = (__bridge id)[self gradientImageForType:type].CGImage;
    layer.bounds = CGRectMake(0.0f, 0.0f, TGVoiceChatActionAreaSide * TGVoiceChatGradientImageScale, TGVoiceChatActionAreaSide * TGVoiceChatGradientImageScale);
    return layer;
}

- (CGRect)areaRect
{
    CGRect bounds = self.bounds;
    return CGRectMake((bounds.size.width - TGVoiceChatActionAreaSide) / 2.0f, (bounds.size.height - TGVoiceChatActionAreaSide) / 2.0f, TGVoiceChatActionAreaSide, TGVoiceChatActionAreaSide);
}

- (CGPoint)gradientPositionForStartPoint:(CGPoint)startPoint
{
    CGRect area = [self areaRect];
    return CGPointMake(area.origin.x + startPoint.x * area.size.width, area.origin.y + startPoint.y * area.size.height);
}

- (void)setupGradientAnimations
{
    if ([_gradientLayer animationForKey:@"movement"] != nil)
        return;
    CGFloat level = _maskBlobView.presentationAudioLevel;
    CGPoint newValue;
    if (level > 0.22f)
        newValue = CGPointMake(TGVoiceChatRandom(0.9f, 1.0f), TGVoiceChatRandom(0.15f, 0.35f));
    else if (level > 0.01f)
        newValue = CGPointMake(TGVoiceChatRandom(0.57f, 0.85f), TGVoiceChatRandom(0.15f, 0.45f));
    else
        newValue = CGPointMake(TGVoiceChatRandom(0.6f, 0.75f), TGVoiceChatRandom(0.25f, 0.45f));
    CGPoint fromPosition = [self gradientPositionForStartPoint:_gradientStartPoint];
    CGPoint toPosition = [self gradientPositionForStartPoint:newValue];
    _gradientStartPoint = newValue;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _gradientLayer.position = toPosition;
    [CATransaction commit];
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"position"];
    animation.fromValue = [NSValue valueWithCGPoint:fromPosition];
    animation.toValue = [NSValue valueWithCGPoint:toPosition];
    animation.duration = TGVoiceChatRandom(0.8f, 1.4f);
    __weak TGVoiceChatActionButton *weakSelf = self;
    animation.delegate = [[TGVoiceChatAnimationCompletion alloc] initWithCompletion:^(bool finished)
    {
        __strong TGVoiceChatActionButton *strongSelf = weakSelf;
        if (strongSelf != nil && finished && strongSelf->_inHierarchy)
            [strongSelf setupGradientAnimations];
    }];
    [_gradientLayer addAnimation:animation forKey:@"movement"];
}

- (void)addAnimation:(CAAnimation *)animation toLayer:(CALayer *)layer forKey:(NSString *)key completion:(void (^)(bool finished))completion
{
    if (completion != nil)
        animation.delegate = [[TGVoiceChatAnimationCompletion alloc] initWithCompletion:completion];
    [layer addAnimation:animation forKey:key];
}

- (CABasicAnimation *)animationWithKeyPath:(NSString *)keyPath from:(id)from to:(id)to duration:(NSTimeInterval)duration timing:(NSString *)timing
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:keyPath];
    animation.fromValue = from;
    animation.toValue = to;
    animation.duration = duration;
    if (timing != nil)
        animation.timingFunction = [CAMediaTimingFunction functionWithName:timing];
    return animation;
}

- (CABasicAnimation *)springScaleAnimationFrom:(CGFloat)from to:(CGFloat)to duration:(NSTimeInterval)duration
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
    animation.fromValue = @(from);
    animation.toValue = @(to);
    animation.duration = duration;
    animation.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.32f :1.3f :0.5f :1.0f];
    return animation;
}

- (CGFloat)presentationScaleOfLayer:(CALayer *)layer fallback:(CGFloat)fallback
{
    CALayer *presentation = (CALayer *)[layer presentationLayer];
    NSNumber *value = [presentation valueForKeyPath:@"transform.scale.x"] ?: [layer valueForKeyPath:@"transform.scale.x"];
    return value != nil ? (CGFloat)[value doubleValue] : fallback;
}

- (void)setupProgressAnimations
{
    if ([_maskProgressLayer animationForKey:@"progressRotation"] != nil)
        return;
    _maskProgressLayer.hidden = false;

    CABasicAnimation *rotation = [self animationWithKeyPath:@"transform.rotation.z" from:@0.0 to:@(M_PI * 2.0) duration:1.0 timing:kCAMediaTimingFunctionLinear];
    rotation.repeatCount = HUGE_VALF;
    [_maskProgressLayer addAnimation:rotation forKey:@"progressRotation"];

    CABasicAnimation *shrink = [self animationWithKeyPath:@"strokeEnd" from:@1.0 to:@0.0 duration:1.0 timing:nil];
    CABasicAnimation *growth = [self animationWithKeyPath:@"strokeEnd" from:@0.0 to:@1.0 duration:1.0 timing:nil];
    growth.beginTime = 1.0;
    CABasicAnimation *rotate = [self animationWithKeyPath:@"transform.rotation.z" from:@0.0 to:@(M_PI * 2.0) duration:1.0 timing:nil];
    rotate.additive = true;
    rotate.beginTime = 1.0;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[shrink, growth, rotate];
    group.duration = 2.0;
    group.repeatCount = HUGE_VALF;
    [_maskProgressLayer addAnimation:group forKey:@"progressGrowth"];
}

- (void)updateGlowScale:(NSNumber *)scale
{
    if (_disableGlowAnimations)
        return;
    if (scale != nil)
    {
        CGFloat value = 0.89f + 0.11f * (CGFloat)[scale doubleValue];
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        _maskGlowLayer.transform = CATransform3DMakeScale(value, value, 1.0f);
        [CATransaction commit];
    }
    else
    {
        CGFloat initialScale = [self presentationScaleOfLayer:_maskGlowLayer fallback:0.89f];
        CGFloat targetScale = _isActive ? 0.89f : 0.85f;
        if (fabs(targetScale - initialScale) > 0.03f)
        {
            _maskGlowLayer.transform = CATransform3DMakeScale(targetScale, targetScale, 1.0f);
            [_maskGlowLayer addAnimation:[self animationWithKeyPath:@"transform.scale" from:@(initialScale) to:@(targetScale) duration:0.3 timing:kCAMediaTimingFunctionEaseInEaseOut] forKey:@"glowScale"];
        }
    }
}

- (void)updateGlowAndGradientWithType:(TGVoiceChatGradientType)type previousType:(NSNumber *)previousType animated:(bool)animated
{
    TGVoiceChatGradientType effectivePrevious = previousType != nil ? (TGVoiceChatGradientType)[previousType intValue] : TGVoiceChatGradientTypeActive;
    CGFloat fallbackScale = effectivePrevious == TGVoiceChatGradientTypeSpeaking ? 0.95f : 0.8f;
    CGFloat initialScale = [self presentationScaleOfLayer:_maskGlowLayer fallback:fallbackScale];

    UIColor *outerColor = nil;
    UIColor *activeColor = nil;
    CGFloat targetScale = 0.85f;
    switch (type)
    {
        case TGVoiceChatGradientTypeSpeaking:
            targetScale = 0.89f;
            outerColor = UIColorRGB(0x134b22);
            activeColor = UIColorRGB(0x33c659);
            break;
        case TGVoiceChatGradientTypeActive:
            outerColor = TGVoiceChatAccentShade(0.36f, 0.0f);
            activeColor = TGVoiceChatAccentShade(1.0f, 0.0f);
            break;
        case TGVoiceChatGradientTypeConnecting:
            targetScale = 0.3f;
            activeColor = TGVoiceChatAccentShade(1.0f, 0.0f);
            break;
        case TGVoiceChatGradientTypeMuted:
            outerColor = UIColorRGB(0x24306b);
            activeColor = UIColorRGB(0x3252ef);
            break;
    }
    if (_colorsUpdated != nil)
        _colorsUpdated(outerColor, activeColor);

    _maskGlowLayer.transform = CATransform3DMakeScale(targetScale, targetScale, 1.0f);
    if (previousType != nil)
        [_maskGlowLayer addAnimation:[self animationWithKeyPath:@"transform.scale" from:@(initialScale) to:@(targetScale) duration:0.3 timing:kCAMediaTimingFunctionEaseInEaseOut] forKey:@"glowScale"];
    else if (animated)
        [_maskGlowLayer addAnimation:[self springScaleAnimationFrom:initialScale to:targetScale duration:0.45] forKey:@"glowScale"];

    TGVoiceChatGradientType colorType = type == TGVoiceChatGradientTypeConnecting ? TGVoiceChatGradientTypeActive : type;
    TGVoiceChatGradientType currentColorType = _gradientType == TGVoiceChatGradientTypeConnecting ? TGVoiceChatGradientTypeActive : _gradientType;
    _gradientType = type;
    if (colorType == currentColorType)
        return;

    CALayer *previousLayer = _gradientLayer;
    CALayer *nextLayer = [self createGradientLayerWithType:colorType];
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    nextLayer.position = previousLayer.position;
    [_foregroundLayer addSublayer:nextLayer];
    [CATransaction commit];
    _gradientLayer = nextLayer;
    CAAnimation *movement = [previousLayer animationForKey:@"movement"];
    if (movement != nil)
    {
        CAAnimation *copiedMovement = [movement copy];
        copiedMovement.delegate = nil;
        [nextLayer addAnimation:copiedMovement forKey:@"movementCopy"];
    }
    if (animated)
    {
        [nextLayer addAnimation:[self animationWithKeyPath:@"opacity" from:@0.0 to:@1.0 duration:0.3 timing:kCAMediaTimingFunctionLinear] forKey:@"opacity"];
        TGDispatchAfter(0.3, dispatch_get_main_queue(), ^
        {
            [previousLayer removeFromSuperlayer];
        });
    }
    else
        [previousLayer removeFromSuperlayer];
}

- (void)setLayer:(CALayer *)layer hidden:(bool)hidden
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    layer.hidden = hidden;
    [CATransaction commit];
}

- (void)showBlobWithSpringFrom:(CGFloat)from duration:(NSTimeInterval)duration
{
    _maskBlobView.hidden = false;
    [_maskBlobView startAnimating:false];
    [_maskBlobView.layer addAnimation:[self springScaleAnimationFrom:from to:1.0f duration:duration] forKey:@"appear"];
}

- (void)hideBlobAnimatedWithGeneration:(int32_t)generation
{
    [_maskBlobView startAnimating:false];
    CABasicAnimation *animation = [self animationWithKeyPath:@"transform.scale" from:@1.0 to:@0.0001 duration:0.15 timing:nil];
    animation.removedOnCompletion = false;
    animation.fillMode = kCAFillModeForwards;
    __weak TGVoiceChatActionButton *weakSelf = self;
    [self addAnimation:animation toLayer:_maskBlobView.layer forKey:@"appear" completion:^(__unused bool finished)
    {
        __strong TGVoiceChatActionButton *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_animationGeneration != generation || strongSelf->_backgroundState != TGVoiceChatBackgroundStateConnecting)
            return;
        strongSelf->_maskBlobView.hidden = true;
        [strongSelf->_maskBlobView stopAnimatingWithDuration:0.0];
        [strongSelf->_maskBlobView.layer removeAnimationForKey:@"appear"];
    }];
}

- (void)playMuteAnimation
{
    [self hideBlobAnimatedWithGeneration:_animationGeneration];
}

- (void)playDeactivationAnimation
{
    if (_animatingDisappearance)
        return;
    _animatingDisappearance = true;
    int32_t generation = _animationGeneration;
    [self setLayer:_growingForegroundCircleLayer hidden:false];
    _disableGlowAnimations = true;
    [_maskGlowLayer removeAllAnimations];
    [self updateGlowAndGradientWithType:TGVoiceChatGradientTypeConnecting previousType:nil animated:true];
    [self hideBlobAnimatedWithGeneration:generation];

    CABasicAnimation *growth = [self animationWithKeyPath:@"transform.scale" from:@0.0001 to:@1.0 duration:0.15 timing:kCAMediaTimingFunctionEaseOut];
    growth.removedOnCompletion = false;
    growth.fillMode = kCAFillModeForwards;
    __weak TGVoiceChatActionButton *weakSelf = self;
    [self addAnimation:growth toLayer:_growingForegroundCircleLayer forKey:@"insideGrowth" completion:^(__unused bool finished)
    {
        __strong TGVoiceChatActionButton *strongSelf = weakSelf;
        if (strongSelf == nil)
            return;
        strongSelf->_animatingDisappearance = false;
        strongSelf->_disableGlowAnimations = false;
        [strongSelf setLayer:strongSelf->_growingForegroundCircleLayer hidden:true];
        if (strongSelf->_backgroundState != TGVoiceChatBackgroundStateConnecting)
            return;
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        strongSelf->_maskGlowLayer.hidden = true;
        strongSelf->_maskCircleLayer.hidden = true;
        [strongSelf->_growingForegroundCircleLayer removeAllAnimations];
        [CATransaction commit];
    }];
}

- (void)playActivationAnimation:(bool)active
{
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _maskCircleLayer.hidden = false;
    _maskProgressLayer.hidden = true;
    _maskGlowLayer.hidden = false;
    [CATransaction commit];
    [_maskGlowLayer removeAllAnimations];
    [self updateGlowAndGradientWithType:active ? TGVoiceChatGradientTypeSpeaking : TGVoiceChatGradientTypeActive previousType:nil animated:true];
    [self showBlobWithSpringFrom:0.1f duration:0.45];
}

- (TGVoiceChatGradientType)gradientTypeForBackgroundState:(TGVoiceChatBackgroundState)state
{
    switch (state)
    {
        case TGVoiceChatBackgroundStateBlobActive:
            return TGVoiceChatGradientTypeSpeaking;
        case TGVoiceChatBackgroundStateBlobMuted:
            return TGVoiceChatGradientTypeActive;
        case TGVoiceChatBackgroundStateDisabled:
            return TGVoiceChatGradientTypeMuted;
        default:
            return TGVoiceChatGradientTypeConnecting;
    }
}

- (void)playConnectionAnimation
{
    CALayer *presentation = (CALayer *)[_maskProgressLayer presentationLayer];
    CGFloat initialRotation = (CGFloat)[[presentation valueForKeyPath:@"transform.rotation.z"] doubleValue];
    NSNumber *strokeValue = [presentation valueForKey:@"strokeEnd"];
    CGFloat initialStrokeEnd = strokeValue != nil ? (CGFloat)[strokeValue doubleValue] : 1.0f;
    [_maskProgressLayer removeAnimationForKey:@"progressGrowth"];
    [_maskProgressLayer removeAnimationForKey:@"progressRotation"];

    NSTimeInterval duration = MAX(0.01, (1.0 - initialStrokeEnd) * 0.3);
    CABasicAnimation *growth = [self animationWithKeyPath:@"strokeEnd" from:@(initialStrokeEnd) to:@1.0 duration:duration timing:kCAMediaTimingFunctionEaseIn];
    CABasicAnimation *rotate = [self animationWithKeyPath:@"transform.rotation.z" from:@(initialRotation) to:@(initialRotation + M_PI * 2.0) duration:duration timing:kCAMediaTimingFunctionEaseIn];
    rotate.additive = true;
    CAAnimationGroup *group = [CAAnimationGroup animation];
    group.animations = @[growth, rotate];
    group.duration = duration;

    __weak TGVoiceChatActionButton *weakSelf = self;
    [self addAnimation:group toLayer:_maskProgressLayer forKey:@"progressCompletion" completion:^(__unused bool finished)
    {
        __strong TGVoiceChatActionButton *strongSelf = weakSelf;
        if (strongSelf == nil || strongSelf->_backgroundState == TGVoiceChatBackgroundStateConnecting)
            return;
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        strongSelf->_foregroundCircleLayer.hidden = false;
        strongSelf->_foregroundCircleLayer.transform = CATransform3DIdentity;
        strongSelf->_maskCircleLayer.hidden = false;
        strongSelf->_maskProgressLayer.hidden = true;
        strongSelf->_maskGlowLayer.hidden = false;
        [CATransaction commit];
        strongSelf->_isActive = strongSelf->_backgroundState == TGVoiceChatBackgroundStateBlobActive;
        [strongSelf updateGlowAndGradientWithType:[strongSelf gradientTypeForBackgroundState:strongSelf->_backgroundState] previousType:nil animated:true];
        [strongSelf showBlobWithSpringFrom:0.1f duration:0.45];

        CABasicAnimation *shrink = [strongSelf animationWithKeyPath:@"transform.scale" from:@1.0 to:@0.0001 duration:0.15 timing:kCAMediaTimingFunctionEaseIn];
        shrink.removedOnCompletion = false;
        shrink.fillMode = kCAFillModeForwards;
        __weak TGVoiceChatActionButton *innerWeakSelf = strongSelf;
        [strongSelf addAnimation:shrink toLayer:strongSelf->_foregroundCircleLayer forKey:@"insideShrink" completion:^(__unused bool innerFinished)
        {
            __strong TGVoiceChatActionButton *innerStrongSelf = innerWeakSelf;
            if (innerStrongSelf == nil)
                return;
            [CATransaction begin];
            [CATransaction setDisableActions:true];
            innerStrongSelf->_foregroundCircleLayer.hidden = true;
            innerStrongSelf->_foregroundCircleLayer.transform = CATransform3DMakeScale(0.0001f, 0.0001f, 1.0f);
            [innerStrongSelf->_foregroundCircleLayer removeAllAnimations];
            [CATransaction commit];
        }];
    }];
}

- (void)updateAnimations
{
    if (!_inHierarchy)
    {
        [_gradientLayer removeAllAnimations];
        [_growingForegroundCircleLayer removeAllAnimations];
        [_maskGlowLayer removeAllAnimations];
        [_maskProgressLayer removeAllAnimations];
        [_maskBlobView stopAnimatingWithDuration:0.0];
        return;
    }

    [self setupGradientAnimations];

    TGVoiceChatBackgroundState transition = _transition;
    _transition = TGVoiceChatBackgroundStateNone;
    switch (_backgroundState)
    {
        case TGVoiceChatBackgroundStateConnecting:
        {
            if (transition != TGVoiceChatBackgroundStateNone)
            {
                [self updateGlowScale:nil];
                if (transition != TGVoiceChatBackgroundStateConnecting)
                    [self playDeactivationAnimation];
            }
            [self setupProgressAnimations];
            _isActive = false;
            break;
        }
        case TGVoiceChatBackgroundStateBlobMuted:
        case TGVoiceChatBackgroundStateBlobActive:
        {
            bool newActive = _backgroundState == TGVoiceChatBackgroundStateBlobActive;
            TGVoiceChatGradientType type = [self gradientTypeForBackgroundState:_backgroundState];
            if (transition == TGVoiceChatBackgroundStateConnecting)
                [self playConnectionAnimation];
            else if (transition == TGVoiceChatBackgroundStateDisabled)
            {
                [self playActivationAnimation:newActive];
                _isActive = newActive;
            }
            else if (transition == TGVoiceChatBackgroundStateBlobMuted || transition == TGVoiceChatBackgroundStateBlobActive)
            {
                [self updateGlowAndGradientWithType:type previousType:@([self gradientTypeForBackgroundState:transition]) animated:true];
                _isActive = newActive;
            }
            else if (_maskBlobView.hidden)
            {
                [self updateGlowAndGradientWithType:type previousType:nil animated:false];
                [CATransaction begin];
                [CATransaction setDisableActions:true];
                _maskCircleLayer.hidden = false;
                _maskProgressLayer.hidden = true;
                _maskGlowLayer.hidden = false;
                [CATransaction commit];
                _maskBlobView.hidden = false;
                [_maskBlobView startAnimating:true];
                _isActive = newActive;
            }
            else
                [_maskBlobView startAnimating:true];
            break;
        }
        case TGVoiceChatBackgroundStateDisabled:
        {
            _isActive = false;
            if (transition == TGVoiceChatBackgroundStateConnecting)
                [self playConnectionAnimation];
            else if (transition == TGVoiceChatBackgroundStateBlobMuted || transition == TGVoiceChatBackgroundStateBlobActive)
            {
                [self updateGlowAndGradientWithType:TGVoiceChatGradientTypeMuted previousType:@([self gradientTypeForBackgroundState:transition]) animated:true];
                [self playMuteAnimation];
            }
            else if (_maskBlobView.hidden)
            {
                [self updateGlowAndGradientWithType:TGVoiceChatGradientTypeMuted previousType:nil animated:false];
                [CATransaction begin];
                [CATransaction setDisableActions:true];
                _maskCircleLayer.hidden = false;
                _maskProgressLayer.hidden = true;
                _maskGlowLayer.hidden = false;
                [CATransaction commit];
                [self showBlobWithSpringFrom:0.1f duration:0.45];
            }
            else
                [_maskBlobView startAnimating:true];
            break;
        }
        default:
            break;
    }
}

- (void)updateBackgroundState:(TGVoiceChatBackgroundState)state animated:(bool)animated
{
    bool hadState = _hasBackgroundState;
    if (!_hasBackgroundState)
    {
        _hasBackgroundState = true;
        animated = false;
    }
    if (state != _backgroundState || !hadState)
    {
        _animationGeneration++;
        _transition = animated ? _backgroundState : TGVoiceChatBackgroundStateNone;
        _backgroundState = state;
    }
    [self updateAnimations];
}

#pragma mark - Icon

- (void)enqueueIconState:(TGVoiceChatIconState)state
{
    if (_iconState == state)
        return;
    TGVoiceChatIconState previous = _iconState;
    _iconState = state;
    if (state != TGVoiceChatIconStateEmpty)
        _iconView.alpha = 1.0f;

    NSString *play = nil;
    NSString *first = nil;
    switch (previous)
    {
        case TGVoiceChatIconStateEmpty:
            if (state == TGVoiceChatIconStateStart)
                first = @"VoiceStart";
            break;
        case TGVoiceChatIconStateSubscribe:
            if (state == TGVoiceChatIconStateUnsubscribe)
                play = @"VoiceCancelReminder";
            else if (state == TGVoiceChatIconStateMute)
                play = @"VoiceSetReminderToMute";
            else if (state == TGVoiceChatIconStateHand)
                play = @"VoiceSetReminderToRaiseHand";
            break;
        case TGVoiceChatIconStateUnsubscribe:
            if (state == TGVoiceChatIconStateSubscribe)
                play = @"VoiceSetReminder";
            else if (state == TGVoiceChatIconStateMute)
                play = @"VoiceCancelReminderToMute";
            else if (state == TGVoiceChatIconStateHand)
                play = @"VoiceCancelReminderToRaiseHand";
            break;
        case TGVoiceChatIconStateStart:
            if (state == TGVoiceChatIconStateMute)
                play = @"VoiceStart";
            break;
        case TGVoiceChatIconStateUnmute:
            if (state == TGVoiceChatIconStateMute)
                play = @"VoiceMute";
            else if (state == TGVoiceChatIconStateHand)
                play = @"VoiceUnmuteToRaiseHand";
            break;
        case TGVoiceChatIconStateMute:
            if (state == TGVoiceChatIconStateStart)
                first = @"VoiceStart";
            else if (state == TGVoiceChatIconStateUnmute)
                play = @"VoiceUnmute";
            else if (state == TGVoiceChatIconStateHand)
                play = @"VoiceMuteToRaiseHand";
            else if (state == TGVoiceChatIconStateSubscribe)
                first = @"VoiceSetReminderToRaiseHand";
            else if (state == TGVoiceChatIconStateUnsubscribe)
                first = @"VoiceCancelReminderToRaiseHand";
            else if (state == TGVoiceChatIconStateEmpty)
                _iconView.alpha = 0.0f;
            break;
        case TGVoiceChatIconStateHand:
            if (state == TGVoiceChatIconStateMute || state == TGVoiceChatIconStateUnmute)
                play = @"VoiceRaiseHandToMute";
            break;
        default:
            break;
    }
    if (play != nil)
        [_iconView playAnimationNamed:play];
    else if (first != nil)
        [_iconView showFirstFrameOfAnimationNamed:first];
}

- (void)playRandomHandAnimation
{
    if (_iconState != TGVoiceChatIconStateHand || ([_iconView.currentName hasPrefix:@"VoiceHand_"] && _iconView.isPlaying))
        return;
    CGFloat value = TGVoiceChatRandom(0.0f, 1.0f);
    NSArray *animations = nil;
    if (value <= 0.01f)
        animations = @[@"VoiceHand_5", @"VoiceHand_6"];
    else if (value <= 0.05f)
        animations = @[@"VoiceHand_9", @"VoiceHand_10"];
    else
        animations = @[@"VoiceHand_1", @"VoiceHand_2", @"VoiceHand_3", @"VoiceHand_4", @"VoiceHand_7", @"VoiceHand_8"];
    [_iconView playAnimationNamed:animations[arc4random_uniform((uint32_t)animations.count)]];
}

#pragma mark - State

- (void)setState:(TGVoiceChatActionButtonState)state title:(NSString *)title subtitle:(NSString *)subtitle animated:(bool)animated
{
    TGVoiceChatActionButtonState previousState = _state;
    _state = state;

    TGVoiceChatBackgroundState backgroundState = TGVoiceChatBackgroundStateConnecting;
    TGVoiceChatIconState icon = TGVoiceChatIconStateMute;
    bool backgroundAnimated = true;
    switch (state)
    {
        case TGVoiceChatActionButtonStateConnecting:
            backgroundState = TGVoiceChatBackgroundStateConnecting;
            icon = _previousIconState != TGVoiceChatIconStateNone ? _previousIconState : TGVoiceChatIconStateMute;
            break;
        case TGVoiceChatActionButtonStateMuted:
            backgroundState = TGVoiceChatBackgroundStateBlobMuted;
            icon = TGVoiceChatIconStateMute;
            break;
        case TGVoiceChatActionButtonStateOn:
            backgroundState = TGVoiceChatBackgroundStateBlobActive;
            icon = TGVoiceChatIconStateUnmute;
            break;
        case TGVoiceChatActionButtonStateCantSpeak:
            backgroundState = TGVoiceChatBackgroundStateDisabled;
            icon = TGVoiceChatIconStateHand;
            break;
        case TGVoiceChatActionButtonStateScheduledStart:
        case TGVoiceChatActionButtonStateScheduledSubscribe:
        case TGVoiceChatActionButtonStateScheduledUnsubscribe:
            backgroundState = TGVoiceChatBackgroundStateDisabled;
            if (previousState == TGVoiceChatActionButtonStateConnecting)
                backgroundAnimated = false;
            icon = state == TGVoiceChatActionButtonStateScheduledStart ? TGVoiceChatIconStateStart : (state == TGVoiceChatActionButtonStateScheduledSubscribe ? TGVoiceChatIconStateSubscribe : TGVoiceChatIconStateUnsubscribe);
            break;
    }
    _previousIconState = icon;
    if (!_hasBackgroundState)
    {
        _iconState = icon;
        NSString *initialName = @"VoiceUnmute";
        if (icon == TGVoiceChatIconStateUnmute)
            initialName = @"VoiceMute";
        else if (icon == TGVoiceChatIconStateHand)
            initialName = @"VoiceMuteToRaiseHand";
        else if (icon == TGVoiceChatIconStateStart)
            initialName = @"VoiceStart";
        else if (icon == TGVoiceChatIconStateSubscribe)
            initialName = @"VoiceSetReminder";
        else if (icon == TGVoiceChatIconStateUnsubscribe)
            initialName = @"VoiceCancelReminder";
        if (icon == TGVoiceChatIconStateMute || icon == TGVoiceChatIconStateStart)
            [_iconView showFirstFrameOfAnimationNamed:initialName];
        else
            [_iconView showLastFrameOfAnimationNamed:initialName];
    }
    else
        [self enqueueIconState:icon];

    [self updateBackgroundState:backgroundState animated:animated && backgroundAnimated];
    [self setTitle:title subtitle:subtitle animated:animated];
}

- (void)crossfadeLabel:(UILabel *)label text:(NSString *)text
{
    if ([label.text isEqualToString:text])
        return;
    if (label.text.length != 0 && label.alpha > 0.0f)
    {
        UILabel *snapshot = [[UILabel alloc] initWithFrame:label.frame];
        snapshot.backgroundColor = [UIColor clearColor];
        snapshot.font = label.font;
        snapshot.textColor = label.textColor;
        snapshot.textAlignment = label.textAlignment;
        snapshot.text = label.text;
        [self insertSubview:snapshot belowSubview:label];
        [UIView animateWithDuration:0.3 animations:^
        {
            snapshot.alpha = 0.0f;
        } completion:^(__unused BOOL finished)
        {
            [snapshot removeFromSuperview];
        }];
        label.alpha = 0.0f;
        label.text = text;
        [UIView animateWithDuration:0.3 animations:^
        {
            label.alpha = 1.0f;
        }];
    }
    else
        label.text = text;
}

- (void)setTitle:(NSString *)title subtitle:(NSString *)subtitle animated:(bool)animated
{
    if (animated)
    {
        [self crossfadeLabel:_titleLabel text:title ?: @""];
        [self crossfadeLabel:_subtitleLabel text:subtitle ?: @""];
    }
    else
    {
        _titleLabel.text = title ?: @"";
        _subtitleLabel.text = subtitle ?: @"";
    }
    [self layoutLabels];
}

- (void)layoutLabels
{
    CGSize size = self.bounds.size;
    CGSize titleSize = [_titleLabel sizeThatFits:CGSizeMake(size.width, CGFLOAT_MAX)];
    CGSize subtitleSize = _subtitleLabel.text.length != 0 ? [_subtitleLabel sizeThatFits:CGSizeMake(size.width, CGFLOAT_MAX)] : CGSizeZero;
    titleSize.width = MIN(size.width, CGCeil(titleSize.width));
    subtitleSize.width = MIN(size.width, CGCeil(subtitleSize.width));
    CGFloat totalHeight = CGCeil(titleSize.height) + CGCeil(subtitleSize.height) + 1.0f;
    CGRect titleFrame = CGRectMake(CGFloor((size.width - titleSize.width) / 2.0f), CGFloor((size.height - totalHeight) / 2.0f) + 84.0f, titleSize.width, CGCeil(titleSize.height));
    _titleLabel.frame = titleFrame;
    _subtitleLabel.frame = CGRectMake(CGFloor((size.width - subtitleSize.width) / 2.0f), CGRectGetMaxY(titleFrame) + 1.0f, subtitleSize.width, CGCeil(subtitleSize.height));
}

- (void)updateLevel:(CGFloat)level
{
    [_maskBlobView updateLevel:level immediately:false];
}

- (void)setPressing:(bool)pressing
{
    if (_pressing == pressing)
        return;
    _pressing = pressing;
    if (pressing && _state == TGVoiceChatActionButtonStateOn)
        _wasActiveWhenPressed = true;
    else if (!pressing)
        _wasActiveWhenPressed = false;
    CGFloat scale = pressing ? 0.9f : 1.0f;
    [UIView animateWithDuration:0.25 delay:0.0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^
    {
        _iconView.transform = CGAffineTransformMakeScale(scale, scale);
    } completion:nil];
}

- (bool)isPointInsideButton:(CGPoint)point
{
    CGRect bounds = self.bounds;
    CGRect hitRect = CGRectInset(bounds, (bounds.size.width - TGVoiceChatActionButtonSide) / 2.0f, (bounds.size.height - TGVoiceChatActionButtonSide) / 2.0f);
    return CGRectContainsPoint(hitRect, point);
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event
{
    if (![self isPointInsideButton:point])
        return nil;
    UIView *result = [super hitTest:point withEvent:event];
    return result != nil ? self : nil;
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    bool inHierarchy = self.window != nil;
    if (_inHierarchy != inHierarchy)
    {
        _inHierarchy = inHierarchy;
        [self updateAnimations];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    bool sizeUpdated = !CGSizeEqualToSize(_previousSize, bounds.size);
    _previousSize = bounds.size;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    CGFloat lineWidth = TGVoiceChatProgressLineWidth();
    CGRect area = [self areaRect];
    CGRect circleFrame = CGRectMake(CGFloor((bounds.size.width - TGVoiceChatActionButtonSide) / 2.0f), CGFloor((bounds.size.height - TGVoiceChatActionButtonSide) / 2.0f), TGVoiceChatActionButtonSide, TGVoiceChatActionButtonSide);

    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _backgroundCircleLayer.frame = circleFrame;
    _foregroundCircleLayer.position = center;
    _foregroundCircleLayer.bounds = CGRectMake(0.0f, 0.0f, TGVoiceChatActionButtonSide - lineWidth, TGVoiceChatActionButtonSide - lineWidth);
    _growingForegroundCircleLayer.position = center;
    _growingForegroundCircleLayer.bounds = _foregroundCircleLayer.bounds;
    _foregroundLayer.frame = bounds;
    _maskLayer.frame = bounds;
    _maskCircleLayer.frame = bounds;
    if (sizeUpdated)
    {
        CGPathRef largerCirclePath = TGVoiceChatCreateOvalPath(CGRectInset(circleFrame, -lineWidth / 2.0f, -lineWidth / 2.0f));
        _maskCircleLayer.path = largerCirclePath;
        CGPathRelease(largerCirclePath);
        _gradientLayer.position = [self gradientPositionForStartPoint:_gradientStartPoint];
    }
    _maskProgressLayer.frame = CGRectInset(circleFrame, -3.0f, -3.0f);
    _maskGlowLayer.bounds = CGRectMake(0.0f, 0.0f, area.size.width, area.size.height);
    _maskGlowLayer.position = center;
    [CATransaction commit];

    _maskBlobView.frame = CGRectMake(area.origin.x + (area.size.width - TGVoiceChatActionBlobSide) / 2.0f, area.origin.y + (area.size.height - TGVoiceChatActionBlobSide) / 2.0f, TGVoiceChatActionBlobSide, TGVoiceChatActionBlobSide);
    [_maskBlobView setNeedsLayout];
    [_maskBlobView layoutIfNeeded];

    _iconView.bounds = CGRectMake(0.0f, 0.0f, 100.0f, 100.0f);
    _iconView.center = center;
    [self layoutLabels];
}

@end
