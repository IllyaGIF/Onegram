#import "TGVoiceBlobView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"
#import "../OnegramRuntime/OGDeviceTier.h"

static CGFloat TGVoiceBlobRandom(void)
{
    return (CGFloat)arc4random_uniform(1000) / 1000.0f;
}

static CGPathRef TGVoiceBlobCreateSmoothPath(const CGPoint *points, NSInteger count, CGFloat smoothness) CF_RETURNS_RETAINED;

static CGPathRef TGVoiceBlobCreateSmoothPath(const CGPoint *points, NSInteger count, CGFloat smoothness)
{
    CGMutablePathRef path = CGPathCreateMutable();
    if (count == 0)
        return path;
    CGPoint inPoints[16];
    CGPoint outPoints[16];
    for (NSInteger index = 0; index < count; index++)
    {
        CGPoint previous = points[(index - 1 + count) % count];
        CGPoint current = points[index];
        CGPoint next = points[(index + 1) % count];
        CGFloat angle = (CGFloat)atan2(-next.y + previous.y, next.x - previous.x);
        angle = angle < 0.0f ? (CGFloat)fabs(angle) : (CGFloat)(2.0 * M_PI) - angle;
        CGFloat inLength = smoothness * (CGFloat)hypot(current.x - previous.x, current.y - previous.y);
        CGFloat outLength = smoothness * (CGFloat)hypot(current.x - next.x, current.y - next.y);
        inPoints[index] = CGPointMake(current.x + inLength * (CGFloat)cos(angle + M_PI), current.y + inLength * (CGFloat)sin(angle + M_PI));
        outPoints[index] = CGPointMake(current.x + outLength * (CGFloat)cos(angle), current.y + outLength * (CGFloat)sin(angle));
    }
    CGPathMoveToPoint(path, NULL, points[0].x, points[0].y);
    for (NSInteger index = 0; index < count; index++)
    {
        NSInteger nextIndex = (index + 1) % count;
        CGPathAddCurveToPoint(path, NULL, outPoints[index].x, outPoints[index].y, inPoints[nextIndex].x, inPoints[nextIndex].y, points[nextIndex].x, points[nextIndex].y);
    }
    CGPathCloseSubpath(path);
    return path;
}

@interface TGVoiceBlobShape : NSObject

@property (nonatomic, strong, readonly) CAShapeLayer *layer;
@property (nonatomic) CGFloat level;

- (instancetype)initWithPointsCount:(NSInteger)pointsCount minRandomness:(CGFloat)minRandomness maxRandomness:(CGFloat)maxRandomness minSpeed:(CGFloat)minSpeed maxSpeed:(CGFloat)maxSpeed minScale:(CGFloat)minScale maxScale:(CGFloat)maxScale isCircle:(bool)isCircle;

- (void)setSize:(CGSize)size;
- (void)updateSpeedLevel:(CGFloat)speedLevel;
- (void)startAnimating;
- (void)stopAnimating;

@end

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 100000
@interface TGVoiceBlobShape () <CAAnimationDelegate>

@end
#endif

@implementation TGVoiceBlobShape
{
    NSInteger _pointsCount;
    CGFloat _smoothness;
    CGFloat _minRandomness;
    CGFloat _maxRandomness;
    CGFloat _minSpeed;
    CGFloat _maxSpeed;
    CGFloat _minScale;
    CGFloat _maxScale;
    bool _isCircle;
    CGFloat _speedLevel;
    CGSize _size;
    bool _animating;
}

- (instancetype)initWithPointsCount:(NSInteger)pointsCount minRandomness:(CGFloat)minRandomness maxRandomness:(CGFloat)maxRandomness minSpeed:(CGFloat)minSpeed maxSpeed:(CGFloat)maxSpeed minScale:(CGFloat)minScale maxScale:(CGFloat)maxScale isCircle:(bool)isCircle
{
    self = [super init];
    if (self != nil)
    {
        _pointsCount = MIN(16, pointsCount);
        _minRandomness = minRandomness;
        _maxRandomness = maxRandomness;
        _minSpeed = minSpeed;
        _maxSpeed = maxSpeed;
        _minScale = minScale;
        _maxScale = maxScale;
        _isCircle = isCircle;
        CGFloat angle = (CGFloat)(M_PI * 2.0) / (CGFloat)_pointsCount;
        _smoothness = ((4.0f / 3.0f) * (CGFloat)tan(angle / 4.0f)) / (CGFloat)sin(angle / 2.0f) / 2.0f;
        _layer = [[CAShapeLayer alloc] init];
        _layer.strokeColor = nil;
        _layer.transform = CATransform3DMakeScale(minScale, minScale, 1.0f);
    }
    return self;
}

- (void)setLevel:(CGFloat)level
{
    if (fabs(level - _level) <= 0.01f)
        return;
    _level = level;
    CGFloat scale = _minScale + (_maxScale - _minScale) * level;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _layer.transform = CATransform3DMakeScale(scale, scale, 1.0f);
    [CATransaction commit];
}

- (void)setSize:(CGSize)size
{
    if (CGSizeEqualToSize(size, _size))
        return;
    _size = size;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _layer.bounds = CGRectMake(-size.width / 2.0f, -size.height / 2.0f, size.width, size.height);
    if (_isCircle || ![TGVoiceBlobView morphingEnabled])
    {
        CGMutablePathRef path = CGPathCreateMutable();
        CGPathAddEllipseInRect(path, NULL, CGRectMake(-size.width / 2.0f, -size.height / 2.0f, size.width, size.height));
        _layer.path = path;
        CGPathRelease(path);
    }
    else
        _layer.path = nil;
    [CATransaction commit];
}

- (void)updateSpeedLevel:(CGFloat)speedLevel
{
    _speedLevel = MAX(_speedLevel, speedLevel);
}

- (CGPathRef)createNextPath CF_RETURNS_RETAINED
{
    CGFloat randomness = _minRandomness + (_maxRandomness - _minRandomness) * _speedLevel;
    CGFloat angle = (CGFloat)(M_PI * 2.0) / (CGFloat)_pointsCount;
    CGFloat rangeStart = 1.0f / (1.0f + randomness / 10.0f);
    CGFloat startAngle = angle * (CGFloat)arc4random_uniform(100) / 100.0f;
    CGPoint points[16];
    for (NSInteger i = 0; i < _pointsCount; i++)
    {
        CGFloat offset = (rangeStart + TGVoiceBlobRandom() * (1.0f - rangeStart)) / 2.0f;
        CGFloat angleRandomness = angle * 0.1f;
        CGFloat randomAngle = angle + angle * ((angleRandomness * (CGFloat)arc4random_uniform(100) / 100.0f) - angleRandomness * 0.5f);
        CGFloat x = (CGFloat)sin(startAngle + (CGFloat)i * randomAngle);
        CGFloat y = (CGFloat)cos(startAngle + (CGFloat)i * randomAngle);
        points[i] = CGPointMake(x * offset * _size.width, y * offset * _size.height);
    }
    return TGVoiceBlobCreateSmoothPath(points, _pointsCount, _smoothness);
}

- (void)startAnimating
{
    if (_animating || _isCircle || ![TGVoiceBlobView morphingEnabled] || _size.width <= 0.0f)
        return;
    _animating = true;
    [self animateToNewShape];
}

- (void)stopAnimating
{
    _animating = false;
    [_layer removeAnimationForKey:@"path"];
}

- (void)animateToNewShape
{
    if (!_animating)
        return;
    if (_layer.path == nil)
    {
        CGPathRef initialPath = [self createNextPath];
        _layer.path = initialPath;
        CGPathRelease(initialPath);
    }
    CGPathRef nextPath = [self createNextPath];
    id previousPath = (__bridge id)_layer.path;
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"path"];
    animation.fromValue = previousPath;
    animation.toValue = (__bridge id)nextPath;
    animation.duration = 1.0 / (_minSpeed + (_maxSpeed - _minSpeed) * _speedLevel);
    animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    animation.removedOnCompletion = false;
    animation.fillMode = kCAFillModeForwards;
    animation.delegate = self;
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _layer.path = nextPath;
    [CATransaction commit];
    CGPathRelease(nextPath);
    [_layer addAnimation:animation forKey:@"path"];
    _speedLevel = 0.0f;
}

- (void)animationDidStop:(CAAnimation *)__unused animation finished:(BOOL)finished
{
    if (finished && _animating)
        [self animateToNewShape];
}

@end

@interface TGVoiceBlobView ()
{
    TGVoiceBlobShape *_smallBlob;
    TGVoiceBlobShape *_mediumBlob;
    TGVoiceBlobShape *_bigBlob;
    CGFloat _maxLevel;
    CGFloat _mediumAlpha;
    CGFloat _bigAlpha;
    CGFloat _audioLevel;
    NSTimer *_levelTimer;
}

@end

@implementation TGVoiceBlobView

+ (bool)morphingEnabled
{
    static bool enabled = true;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        enabled = OGDeviceTierCurrent() != OGDeviceTierLow;
    });
    return enabled;
}

- (instancetype)initWithFrame:(CGRect)frame maxLevel:(CGFloat)maxLevel smallBlobRange:(TGVoiceBlobRange)smallBlobRange mediumBlobRange:(TGVoiceBlobRange)mediumBlobRange bigBlobRange:(TGVoiceBlobRange)bigBlobRange mediumAlpha:(CGFloat)mediumAlpha bigAlpha:(CGFloat)bigAlpha
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        _maxLevel = maxLevel;
        _mediumAlpha = mediumAlpha;
        _bigAlpha = bigAlpha;
        _smallBlob = [[TGVoiceBlobShape alloc] initWithPointsCount:8 minRandomness:0.1f maxRandomness:0.5f minSpeed:0.2f maxSpeed:0.6f minScale:smallBlobRange.min maxScale:smallBlobRange.max isCircle:true];
        _mediumBlob = [[TGVoiceBlobShape alloc] initWithPointsCount:8 minRandomness:1.0f maxRandomness:1.0f minSpeed:0.9f maxSpeed:4.0f minScale:mediumBlobRange.min maxScale:mediumBlobRange.max isCircle:false];
        _bigBlob = [[TGVoiceBlobShape alloc] initWithPointsCount:8 minRandomness:1.0f maxRandomness:1.0f minSpeed:0.9f maxSpeed:4.0f minScale:bigBlobRange.min maxScale:bigBlobRange.max isCircle:false];
        [self.layer addSublayer:_bigBlob.layer];
        [self.layer addSublayer:_mediumBlob.layer];
        if (smallBlobRange.max > 0.0f)
            [self.layer addSublayer:_smallBlob.layer];
    }
    return self;
}

- (void)dealloc
{
    [_levelTimer invalidate];
    [_smallBlob stopAnimating];
    [_mediumBlob stopAnimating];
    [_bigBlob stopAnimating];
}

- (void)setColor:(UIColor *)color animated:(bool)animated
{
    NSArray *shapes = @[_smallBlob, _mediumBlob, _bigBlob];
    NSArray *alphas = @[@1.0, @(_mediumAlpha), @(_bigAlpha)];
    for (NSUInteger i = 0; i < shapes.count; i++)
    {
        CAShapeLayer *layer = ((TGVoiceBlobShape *)shapes[i]).layer;
        CGColorRef previous = layer.fillColor;
        UIColor *target = [color colorWithAlphaComponent:CGColorGetAlpha(color.CGColor) * (CGFloat)[alphas[i] doubleValue]];
        if (animated && previous != NULL)
        {
            CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"fillColor"];
            animation.fromValue = (__bridge id)previous;
            animation.toValue = (__bridge id)target.CGColor;
            animation.duration = 0.3;
            [layer addAnimation:animation forKey:@"fillColor"];
        }
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        layer.fillColor = target.CGColor;
        [CATransaction commit];
    }
}

- (void)updateLevel:(CGFloat)level immediately:(bool)immediately
{
    CGFloat normalized = MIN(1.0f, MAX(0.0f, level / _maxLevel));
    [_smallBlob updateSpeedLevel:normalized];
    [_mediumBlob updateSpeedLevel:normalized];
    [_bigBlob updateSpeedLevel:normalized];
    _audioLevel = normalized;
    if (immediately)
    {
        _presentationAudioLevel = normalized;
        [self applyPresentationLevel];
    }
}

- (void)applyPresentationLevel
{
    _smallBlob.level = _presentationAudioLevel;
    _mediumBlob.level = _presentationAudioLevel;
    _bigBlob.level = _presentationAudioLevel;
    if (_scaleUpdated != nil)
        _scaleUpdated(_presentationAudioLevel);
}

- (void)levelTimerEvent
{
    _presentationAudioLevel = _presentationAudioLevel * 0.81f + _audioLevel * 0.19f;
    [self applyPresentationLevel];
}

- (void)animateScaleOfLayer:(CALayer *)layer from:(CGFloat)from to:(CGFloat)to duration:(NSTimeInterval)duration
{
    CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"sublayerTransform.scale"];
    animation.fromValue = @(from);
    animation.toValue = @(to);
    animation.duration = duration;
    animation.removedOnCompletion = false;
    animation.fillMode = kCAFillModeForwards;
    [layer addAnimation:animation forKey:@"blobScale"];
}

- (void)startAnimating:(bool)immediately
{
    if (_isAnimating)
        return;
    _isAnimating = true;
    if (immediately)
        [self.layer removeAnimationForKey:@"blobScale"];
    else
        [self animateScaleOfLayer:self.layer from:0.75f to:1.0f duration:0.35];
    [self updateBlobsState];
    if (_levelTimer == nil)
    {
        _levelTimer = [TGTimerTarget scheduledMainThreadTimerWithTarget:self action:@selector(levelTimerEvent) interval:1.0 / 30.0 repeat:true runLoopModes:NSRunLoopCommonModes];
    }
}

- (void)stopAnimatingWithDuration:(NSTimeInterval)duration
{
    if (!_isAnimating)
        return;
    _isAnimating = false;
    [self animateScaleOfLayer:self.layer from:1.0f to:0.75f duration:duration];
    [self updateBlobsState];
    [_levelTimer invalidate];
    _levelTimer = nil;
}

- (void)updateBlobsState
{
    if (_isAnimating && self.bounds.size.width > 0.0f)
    {
        [_mediumBlob startAnimating];
        [_bigBlob startAnimating];
    }
    else
    {
        [_mediumBlob stopAnimating];
        [_bigBlob stopAnimating];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    CGRect bounds = self.bounds;
    CGPoint center = CGPointMake(CGRectGetMidX(bounds), CGRectGetMidY(bounds));
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    for (TGVoiceBlobShape *shape in @[_smallBlob, _mediumBlob, _bigBlob])
    {
        [shape setSize:bounds.size];
        shape.layer.position = center;
    }
    [CATransaction commit];
    [self updateBlobsState];
}

@end
