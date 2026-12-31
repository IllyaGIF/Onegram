#import "TGMessageImageView.h"

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import <AVFoundation/AVFoundation.h>

#import "../submodules/LegacyComponents/LegacyComponents/UIImage+TG.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernButton.h"

#import "TGMessageImageViewModel.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGMessageImageViewOverlayView.h"
#import "TGMessageImageViewTimestampView.h"
#import "TGMessageImageAdditionalDataView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGStaticBackdropImageData.h"

#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryTransitionView.h"

#import "TGInlineVideoView.h"
#import "../submodules/LegacyComponents/LegacyComponents/TGModernGalleryVideoView.h"

#import "TGAudioSessionManager.h"

static const CGFloat timestampWidth = 200.0f;
static const CGFloat timestampHeight = 18.0f;
static const CGFloat timestampRightPadding = 6.0f;
static const CGFloat timestampBottomPadding = 6.0f;

static const CGFloat additionalDataHeight = 18.0f;
static const CGFloat additionalDataLeftPadding = 6.0f;
static const CGFloat additionalDataTopPadding = 6.0f;

@interface TGMessageImageViewContainer () <TGModernGalleryTransitionView>
{
    UIImageView *_cutoutView;
}

@end

static bool TGMessageImageDustPointInside(CGFloat x, CGFloat y, CGRect area, CGFloat radius)
{
    CGFloat centerX = MAX(CGRectGetMinX(area) + radius, MIN(x, CGRectGetMaxX(area) - radius));
    CGFloat centerY = MAX(CGRectGetMinY(area) + radius, MIN(y, CGRectGetMaxY(area) - radius));
    return (x - centerX) * (x - centerX) + (y - centerY) * (y - centerY) <= radius * radius;
}

static CGFloat TGMessageImageDustRandom(uint32_t *state)
{
    *state = *state * 1664525u + 1013904223u;
    return (CGFloat)(*state >> 8) / 16777216.0f;
}

static UIImage *TGMessageImageDustTexture(CGSize size, CGFloat cornerRadius, uint32_t seed)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    
    NSString *key = [[NSString alloc] initWithFormat:@"%d_%d_%d_%u", (int)size.width, (int)size.height, (int)cornerRadius, seed];
    UIImage *image = [cache objectForKey:key];
    if (image != nil)
        return image;
    
    const CGFloat margin = 2.5f;
    CGRect area = CGRectInset(CGRectMake(0.0f, 0.0f, size.width, size.height), margin, margin);
    if (area.size.width < 1.0f || area.size.height < 1.0f)
        return nil;
    CGFloat radius = MAX(0.0f, MIN(cornerRadius, MIN(size.width, size.height) / 2.0f) - margin);
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    
    uint32_t state = seed;
    int count = (int)(area.size.width * area.size.height / 18.0f);
    for (int i = 0; i < count; i++)
    {
        CGFloat x = area.origin.x + TGMessageImageDustRandom(&state) * area.size.width;
        CGFloat y = area.origin.y + TGMessageImageDustRandom(&state) * area.size.height;
        CGFloat dotSize = 0.5f + TGMessageImageDustRandom(&state) * 0.9f;
        CGFloat alpha = 0.3f + TGMessageImageDustRandom(&state) * 0.7f;
        if (!TGMessageImageDustPointInside(x, y, area, radius))
            continue;
        CGContextSetRGBFillColor(context, 1.0f, 1.0f, 1.0f, alpha);
        CGContextFillRect(context, CGRectMake(x - dotSize / 2.0f, y - dotSize / 2.0f, dotSize, dotSize));
    }
    
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    
    if (image != nil)
    {
        if (cache.count >= 8)
            [cache removeAllObjects];
        [cache setObject:image forKey:key];
    }
    return image;
}

static UIImage *TGMessageImageDustShade(CGSize size, CGFloat cornerRadius)
{
    static NSMutableDictionary *cache = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        cache = [[NSMutableDictionary alloc] init];
    });
    
    NSString *key = [[NSString alloc] initWithFormat:@"%d_%d_%d", (int)size.width, (int)size.height, (int)cornerRadius];
    UIImage *image = [cache objectForKey:key];
    if (image != nil)
        return image;
    if (size.width < 1.0f || size.height < 1.0f)
        return nil;
    
    UIGraphicsBeginImageContextWithOptions(size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGFloat radius = MIN(cornerRadius, MIN(size.width, size.height) / 2.0f);
    CGContextSetRGBFillColor(context, 0.0f, 0.0f, 0.0f, 0.4f);
    CGContextAddPath(context, [UIBezierPath bezierPathWithRoundedRect:CGRectMake(0.0f, 0.0f, size.width, size.height) cornerRadius:radius].CGPath);
    CGContextFillPath(context);
    image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    
    if (image != nil)
    {
        if (cache.count >= 8)
            [cache removeAllObjects];
        [cache setObject:image forKey:key];
    }
    return image;
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
static Class TGMessageImageDustEmitterLayerClass(void)
{
    static Class emitterLayerClass = Nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        if (NSClassFromString(@"CAEmitterCell") != Nil)
            emitterLayerClass = NSClassFromString(@"CAEmitterLayer");
    });
    return emitterLayerClass;
}

static CGImageRef TGMessageImageDustSpeckleImage(void)
{
    static CGImageRef image = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        const size_t side = 3;
        CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
        CGContextRef context = CGBitmapContextCreate(NULL, side, side, 8, side * 4, colorSpace, kCGImageAlphaPremultipliedLast);
        CGColorSpaceRelease(colorSpace);
        if (context == NULL)
            return;
        CGContextSetRGBFillColor(context, 1.0f, 1.0f, 1.0f, 1.0f);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, (CGFloat)side, (CGFloat)side));
        image = CGBitmapContextCreateImage(context);
        CGContextRelease(context);
    });
    return image;
}

static CGFloat TGMessageImageDustUniform(void)
{
    return (CGFloat)arc4random_uniform(1 << 24) / (CGFloat)(1 << 24);
}

static id TGMessageImageDustBehavior(NSString *type)
{
    static Class behaviorClass = Nil;
    static SEL selector = NULL;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        Class candidateClass = NSClassFromString(@"CAEmitterBehavior");
        SEL candidateSelector = NSSelectorFromString(@"behaviorWithType:");
        if (candidateClass != Nil && [candidateClass respondsToSelector:candidateSelector])
        {
            behaviorClass = candidateClass;
            selector = candidateSelector;
        }
    });
    if (behaviorClass == Nil)
        return nil;
    id (*create)(id, SEL, NSString *) = (id (*)(id, SEL, NSString *))[behaviorClass methodForSelector:selector];
    return create(behaviorClass, selector, type);
}

static id TGMessageImageDustAttractor(NSString *name)
{
    id attractor = TGMessageImageDustBehavior(@"simpleAttractor");
    [attractor setValue:name forKey:@"name"];
    [attractor setValue:@20.0f forKey:@"falloff"];
    [attractor setValue:@35.0f forKey:@"radius"];
    [attractor setValue:@5.0f forKey:@"stiffness"];
    [attractor setValue:[NSValue valueWithCGPoint:CGPointZero] forKey:@"position"];
    return attractor;
}

static NSArray *TGMessageImageDustBehaviors(void)
{
    id alphaBehavior = TGMessageImageDustBehavior(@"valueOverLife");
    id scaleBehavior = TGMessageImageDustBehavior(@"valueOverLife");
    id firstAttractor = TGMessageImageDustAttractor(@"randomAttractor0");
    id secondAttractor = TGMessageImageDustAttractor(@"randomAttractor1");
    if (alphaBehavior == nil || scaleBehavior == nil || firstAttractor == nil || secondAttractor == nil)
        return nil;
    
    [alphaBehavior setValue:@"color.alpha" forKey:@"keyPath"];
    [alphaBehavior setValue:@[@0.0f, @0.0f, @1.0f, @0.0f, @-1.0f] forKey:@"values"];
    [alphaBehavior setValue:@true forKey:@"additive"];
    
    [scaleBehavior setValue:@"scale" forKey:@"keyPath"];
    [scaleBehavior setValue:@[@0.0f, @0.5f] forKey:@"values"];
    [scaleBehavior setValue:@[@0.0f, @0.05f] forKey:@"locations"];
    
    return @[firstAttractor, secondAttractor, alphaBehavior, scaleBehavior];
}
#endif

@interface TGMessageImageDustView : UIView
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    CAEmitterLayer *_emitterLayer;
    bool _emitterUsesBehaviors;
    NSTimer *_attractorTimer;
#endif
    NSArray *_textureLayers;
    CGSize _layoutSize;
    CGFloat _layoutCornerRadius;
}

@property (nonatomic) CGFloat cornerRadius;

@end

@implementation TGMessageImageDustView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;
        self.backgroundColor = [UIColor clearColor];
        
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
        Class emitterLayerClass = TGMessageImageDustEmitterLayerClass();
        if (emitterLayerClass != Nil)
        {
            NSArray *behaviors = TGMessageImageDustBehaviors();
            _emitterUsesBehaviors = behaviors != nil;
            
            CAEmitterCell *cell = [NSClassFromString(@"CAEmitterCell") emitterCell];
            cell.name = @"dustCell";
            cell.contents = (__bridge id)TGMessageImageDustSpeckleImage();
            cell.emissionRange = (CGFloat)(M_PI * 2.0);
            cell.scale = 0.5f;
            [cell setValue:@"point" forKey:@"particleType"];
            [cell setValue:@3.0f forKey:@"mass"];
            [cell setValue:@2.0f forKey:@"massRange"];
            if (_emitterUsesBehaviors)
            {
                cell.color = [UIColor colorWithWhite:1.0f alpha:0.0f].CGColor;
                cell.alphaRange = 1.0f;
                cell.lifetime = 8.0f;
                cell.velocityRange = 0.0f;
            }
            else
            {
                cell.color = [UIColor colorWithWhite:1.0f alpha:0.5f].CGColor;
                cell.alphaRange = 0.5f;
                cell.alphaSpeed = -0.35f;
                cell.lifetime = 2.5f;
                cell.lifetimeRange = 1.0f;
                cell.scaleRange = 0.2f;
                cell.velocityRange = 4.0f;
            }
            
            _emitterLayer = [emitterLayerClass layer];
            _emitterLayer.masksToBounds = true;
            _emitterLayer.lifetime = 1.0f;
            _emitterLayer.birthRate = 0.0f;
            _emitterLayer.seed = arc4random();
            _emitterLayer.emitterShape = @"rectangle";
            _emitterLayer.emitterCells = @[cell];
            if (behaviors != nil)
                [_emitterLayer setValue:behaviors forKey:@"emitterBehaviors"];
            [self.layer addSublayer:_emitterLayer];
        }
        else
#endif
        {
            NSMutableArray *textureLayers = [[NSMutableArray alloc] init];
            for (int i = 0; i < 3; i++)
            {
                CALayer *layer = [[CALayer alloc] init];
                [self.layer addSublayer:layer];
                [textureLayers addObject:layer];
            }
            _textureLayers = textureLayers;
        }
    }
    return self;
}

- (void)setCornerRadius:(CGFloat)cornerRadius
{
    if (ABS(_cornerRadius - cornerRadius) > FLT_EPSILON)
    {
        _cornerRadius = cornerRadius;
        [self setNeedsLayout];
    }
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    
    CGSize size = self.bounds.size;
    if (CGSizeEqualToSize(size, _layoutSize) && ABS(_layoutCornerRadius - _cornerRadius) < FLT_EPSILON)
        return;
    
    _layoutSize = size;
    _layoutCornerRadius = _cornerRadius;
    
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    OGCompatLayerSetContentsScale(self.layer, TGScreenScaling());
    self.layer.contents = (__bridge id)TGMessageImageDustShade(size, _cornerRadius).CGImage;
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer != nil)
    {
        _emitterLayer.frame = self.bounds;
        _emitterLayer.cornerRadius = MIN(_cornerRadius, MIN(size.width, size.height) / 2.0f);
        _emitterLayer.emitterPosition = CGPointMake(size.width / 2.0f, size.height / 2.0f);
        _emitterLayer.emitterSize = size;
        float birthRate = (float)MIN(100000.0f, size.width * size.height * (_emitterUsesBehaviors ? 0.02f : 0.06f));
        [_emitterLayer setValue:@(birthRate) forKeyPath:@"emitterCells.dustCell.birthRate"];
    }
#endif
    for (NSUInteger i = 0; i < _textureLayers.count; i++)
    {
        CALayer *layer = [_textureLayers objectAtIndex:i];
        layer.frame = self.bounds;
        OGCompatLayerSetContentsScale(layer, TGScreenScaling());
        layer.contents = (__bridge id)TGMessageImageDustTexture(size, _cornerRadius, 0x5eed1u + (uint32_t)i).CGImage;
    }
    [CATransaction commit];
    
    if (_textureLayers.count != 0)
    {
        [self stopAnimations];
        if (self.window != nil)
            [self startAnimations];
    }
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    
    if (self.window != nil)
        [self startAnimations];
    else
        [self stopAnimations];
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
- (void)updateAttractors
{
    CGSize size = self.bounds.size;
    [_emitterLayer setValue:[NSValue valueWithCGPoint:CGPointMake(TGMessageImageDustUniform() * size.width, TGMessageImageDustUniform() * size.height)] forKeyPath:@"emitterBehaviors.randomAttractor0.position"];
    [_emitterLayer setValue:[NSValue valueWithCGPoint:CGPointMake(TGMessageImageDustUniform() * size.width, TGMessageImageDustUniform() * size.height)] forKeyPath:@"emitterBehaviors.randomAttractor1.position"];
}
#endif

- (void)addTwinkleToLayer:(CALayer *)layer duration:(NSTimeInterval)duration offset:(CGPoint)offset
{
    CABasicAnimation *opacity = [CABasicAnimation animationWithKeyPath:@"opacity"];
    opacity.fromValue = @1.0f;
    opacity.toValue = @0.0f;
    opacity.duration = duration;
    opacity.autoreverses = true;
    opacity.repeatCount = HUGE_VALF;
    opacity.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:opacity forKey:@"dustOpacity"];
    
    CGPoint position = layer.position;
    CABasicAnimation *drift = [CABasicAnimation animationWithKeyPath:@"position"];
    drift.fromValue = [NSValue valueWithCGPoint:position];
    drift.toValue = [NSValue valueWithCGPoint:CGPointMake(position.x + offset.x, position.y + offset.y)];
    drift.duration = duration * 1.7;
    drift.autoreverses = true;
    drift.repeatCount = HUGE_VALF;
    drift.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
    [layer addAnimation:drift forKey:@"dustDrift"];
}

- (void)startAnimations
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer != nil)
    {
        if (_emitterLayer.birthRate > FLT_EPSILON)
            return;
        
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        _emitterLayer.beginTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil] - (_emitterUsesBehaviors ? 8.0 : 3.5);
        _emitterLayer.birthRate = 1.0f;
        if (_emitterUsesBehaviors)
            [self updateAttractors];
        [CATransaction commit];
        
        if (_emitterUsesBehaviors)
        {
            _attractorTimer = [NSTimer timerWithTimeInterval:1.0 target:self selector:@selector(updateAttractors) userInfo:nil repeats:true];
            [[NSRunLoop mainRunLoop] addTimer:_attractorTimer forMode:NSRunLoopCommonModes];
        }
        return;
    }
#endif
    if (_textureLayers.count != 3)
        return;
    CALayer *firstLayer = [_textureLayers objectAtIndex:0];
    CALayer *secondLayer = [_textureLayers objectAtIndex:1];
    CALayer *thirdLayer = [_textureLayers objectAtIndex:2];
    if ([firstLayer animationForKey:@"dustOpacity"] != nil)
        return;
    [self addTwinkleToLayer:firstLayer duration:1.1 offset:CGPointMake(2.0f, -1.5f)];
    [self addTwinkleToLayer:secondLayer duration:1.6 offset:CGPointMake(-1.5f, 2.0f)];
    [self addTwinkleToLayer:thirdLayer duration:2.2 offset:CGPointMake(-2.0f, -1.0f)];
    secondLayer.timeOffset = 0.7;
    thirdLayer.timeOffset = 1.5;
}

- (void)stopAnimations
{
#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 50000
    if (_emitterLayer != nil)
    {
        [_attractorTimer invalidate];
        _attractorTimer = nil;
        [CATransaction begin];
        [CATransaction setDisableActions:true];
        _emitterLayer.birthRate = 0.0f;
        [CATransaction commit];
        return;
    }
#endif
    for (CALayer *layer in _textureLayers)
    {
        [layer removeAllAnimations];
    }
}

@end

@interface TGMessageImageView ()
{
    TGModernButton *_buttonView;
    TGMessageImageViewOverlayView *_overlayView;
    
    TGMessageImageAdditionalDataView *_additionalDataView;
    TGStaticBackdropAreaData *_additionalDataBackdropArea;
    int _additionalDataPosition;
    CGPoint _additionalDataOffset;
    
    UIImageView *_detailStringsBackground;
    UILabel *_detailStringLabel1;
    UILabel *_detailStringLabel2;
    UIEdgeInsets _detailStringsEdgeInsets;
    
    int _timestampPosition;
    
    bool _blurless;
    CGFloat _overlayDiameter;
    CGPoint _timestampOffset;
    UIColor *_timestampColor;
    
    TGInlineVideoView *_inlineVideoView;
    
    UIView *_videoViewWrapper;
    TGModernGalleryVideoView *_videoView;
    
    TGMessageImageDustView *_dustView;
}

@property (nonatomic, strong) NSString *viewIdentifier;
@property (nonatomic, strong) NSString *viewStateIdentifier;

@property (nonatomic, strong) TGMessageImageViewTimestampView *timestampView;
@property (nonatomic, readonly) bool timestampUnlimitedWidth;

@end

@implementation TGMessageImageView

- (void)loadUri:(NSString *)uri withOptions:(NSDictionary *)options
{
    self.viewStateIdentifier = [[NSString alloc] initWithFormat:@"TGMessageImageView/%@", uri];
    
    [super loadUri:uri withOptions:options];
}

- (void)willBecomeRecycled
{
    self.viewStateIdentifier = nil;
    
    [_timestampView setDisplayProgress:false];
    [self setSpoilerCovered:false animated:false];
    
    [self reset];
    
    [_inlineVideoView setVideoPathSignal:nil];
    
    [_inlineVideoView removeFromSuperview];
    _inlineVideoView = nil;
    
    [_videoView removeFromSuperview];
    _videoView = nil;
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _overlayDiameter = 50.0f;
        _timestampTextColor = [UIColor whiteColor];
        
        if (iosMajorVersion() >= 11)
            self.accessibilityIgnoresInvertColors = true;
        
        _buttonView = [[TGModernButton alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _overlayDiameter, _overlayDiameter)];
        _buttonView.adjustsImageWhenHighlighted = false;
        _buttonView.exclusiveTouch = true;
        _buttonView.modernHighlight = true;
        [_buttonView addTarget:self action:@selector(actionButtonPressed) forControlEvents:UIControlEventTouchUpInside];
        
        _overlayView = [[TGMessageImageViewOverlayView alloc] initWithFrame:CGRectMake(0.0f, 0.0f, _overlayDiameter, _overlayDiameter)];
        [_overlayView setRadius:_overlayDiameter];
        _overlayView.userInteractionEnabled = false;
        [_buttonView addSubview:_overlayView];
    }
    return self;
}

- (UIImage *)highlightImageForDiameter:(CGFloat)diameter
{
    static NSMutableDictionary *dict = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^
    {
        dict = [[NSMutableDictionary alloc] init];
    });
    
    UIImage *image = dict[@(diameter)];
    if (image != nil)
        return image;
    
    if (diameter > FLT_EPSILON)
    {
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter), false, 0.0f);
        CGContextRef context = UIGraphicsGetCurrentContext();
        CGContextSetFillColorWithColor(context, UIColorRGBA(0x000000, 0.4f).CGColor);
        CGContextFillEllipseInRect(context, CGRectMake(0.0f, 0.0f, diameter, diameter));
        image = UIGraphicsGetImageFromCurrentImageContext();
        UIGraphicsEndImageContext();
        
        dict[@(diameter)] = image;
    }
    
    return image;
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    CGRect buttonFrame = _buttonView.frame;
    buttonFrame.origin = CGPointMake(TGScreenPixelFloor((frame.size.width - buttonFrame.size.width) / 2.0f), TGScreenPixelFloor((frame.size.height - buttonFrame.size.height) / 2.0f));
    if (!CGRectEqualToRect(_buttonView.frame, buttonFrame))
    {
        _buttonView.frame = buttonFrame;
    }
    
    [self _updateTimestampViewFrame];
    
    if (_dustView != nil)
        _dustView.frame = self.bounds;
    
    if (_detailStringsBackground.superview != nil)
    {
        CGFloat height = _detailStringsBackground.frame.size.height;
        _detailStringsBackground.frame = CGRectMake(_detailStringsEdgeInsets.left, self.frame.size.height - height - _detailStringsEdgeInsets.bottom + 1, self.frame.size.width - _detailStringsEdgeInsets.left - _detailStringsEdgeInsets.right, height);
    }
    
    CGRect bounds = self.bounds;
    bounds.origin.x += _inlineVideoInsets.left;
    bounds.origin.y += _inlineVideoInsets.top;
    bounds.size.width -= _inlineVideoInsets.left + _inlineVideoInsets.right;
    bounds.size.height -= _inlineVideoInsets.top + _inlineVideoInsets.bottom;
    _inlineVideoView.frame = bounds;
}

- (void)_updateTimestampViewFrame
{
    CGFloat maxTimestampWidth = _timestampUnlimitedWidth ? 1000.0f : self.frame.size.width - 34.0f;
    CGFloat nominalMaximumTimestampWidth = maxTimestampWidth + 34.0f;
    if (_flexibleTimestamp) {
        maxTimestampWidth = 120.0f;
    }
    CGSize currentSize = [_timestampView sizeForMaxWidth:maxTimestampWidth];
    if (_timestampPosition == TGMessageImageViewTimestampPositionDefault)
    {
        CGFloat offset = MAX(0.0f, currentSize.width - nominalMaximumTimestampWidth);
        _timestampView.frame = CGRectMake(self.frame.size.width - currentSize.width - timestampRightPadding + offset + _timestampOffset.x, self.frame.size.height - timestampHeight - timestampBottomPadding + _timestampOffset.y, currentSize.width, timestampHeight);
    }
    else if (_timestampPosition == TGMessageImageViewTimestampPositionLeft)
    {
        _timestampView.frame = CGRectMake(-currentSize.width + _timestampOffset.x, self.frame.size.height - timestampHeight - timestampBottomPadding + _timestampOffset.y, currentSize.width, timestampHeight);
    }
    else if (_timestampPosition == TGMessageImageViewTimestampPositionRight)
    {
        _timestampView.frame = CGRectMake(self.frame.size.width - currentSize.width + _timestampOffset.x, self.frame.size.height - timestampHeight - timestampBottomPadding + _timestampOffset.y, currentSize.width, timestampHeight);
    }
    else if (_timestampPosition == TGMessageImageViewTimestampPositionRightLong)
    {
        _timestampView.frame = CGRectMake(self.frame.size.width + _timestampOffset.x, self.frame.size.height - timestampHeight - timestampBottomPadding + _timestampOffset.y, currentSize.width, timestampHeight);
    }
}

- (void)performTransitionToImage:(UIImage *)image partial:(bool)partial duration:(NSTimeInterval)duration
{
    [super performTransitionToImage:image partial:partial duration:duration];
    
    TGStaticBackdropImageData *backdropData = [image staticBackdropImageData];
    UIImage *actionCircleImage = [backdropData backdropAreaForKey:TGStaticBackdropMessageActionCircle].background;
    
    [_overlayView setBlurredBackgroundImage:actionCircleImage];
    
    [_timestampView setBackdropArea:[backdropData backdropAreaForKey:TGStaticBackdropMessageTimestamp] transitionDuration:duration];
    
    _additionalDataBackdropArea = [backdropData backdropAreaForKey:TGStaticBackdropMessageAdditionalData];
    [_additionalDataView setBackdropArea:_additionalDataBackdropArea transitionDuration:duration];
    
    if (!partial && _completionBlock)
        _completionBlock(self);
}

- (void)performProgressUpdate:(CGFloat)progress
{
    if (_progressBlock)
        _progressBlock(self, progress);
}

- (void)setBlurlessOverlay:(bool)blurless
{
    _blurless = blurless;
    
    [_overlayView setBlurless:blurless];
}

- (void)setOverlayBackgroundColorHint:(UIColor *)overlayBackgroundColorHint
{
    _overlayBackgroundColorHint = overlayBackgroundColorHint;
    
    [_overlayView setOverlayBackgroundColorHint:overlayBackgroundColorHint];
}

- (void)setOverlayDiameter:(CGFloat)overlayDiameter
{
    _overlayDiameter = overlayDiameter;
    
    [_overlayView setRadius:overlayDiameter];
    
    _buttonView.frame = CGRectMake(TGScreenPixelFloor((self.frame.size.width - overlayDiameter) / 2.0f), TGScreenPixelFloor((self.frame.size.height - overlayDiameter) / 2.0f), overlayDiameter, overlayDiameter);
    
    if (ABS(overlayDiameter - _overlayDiameter) > FLT_EPSILON)
    {
        _buttonView.highlightImage = [self highlightImageForDiameter:_overlayDiameter];
    }
}

- (void)setOverlayType:(int)overlayType
{
    [self setOverlayType:overlayType animated:false];
}

- (void)setDustCornerRadius:(CGFloat)dustCornerRadius
{
    _dustCornerRadius = dustCornerRadius;
    _dustView.cornerRadius = dustCornerRadius;
}

- (void)setSpoilerCovered:(bool)spoilerCovered animated:(bool)animated
{
    if (_spoilerCovered == spoilerCovered)
        return;
    _spoilerCovered = spoilerCovered;
    [self _updateDustAnimated:animated];
}

- (void)_updateDustAnimated:(bool)animated
{
    bool visible = _spoilerCovered || _overlayType == TGMessageImageViewOverlaySecret || _overlayType == TGMessageImageViewOverlaySecretViewOnce;
    if (visible)
    {
        if (_dustView == nil)
        {
            _dustView = [[TGMessageImageDustView alloc] initWithFrame:self.bounds];
            _dustView.cornerRadius = _dustCornerRadius;
        }
        _dustView.alpha = 1.0f;
        if (_dustView.superview != self)
        {
            UIView *anchorView = nil;
            for (UIView *subview in self.subviews)
            {
                if (subview == _buttonView || subview == _timestampView || subview == _additionalDataView || subview == _detailStringsBackground)
                {
                    anchorView = subview;
                    break;
                }
            }
            if (anchorView != nil)
                [self insertSubview:_dustView belowSubview:anchorView];
            else
                [self addSubview:_dustView];
        }
    }
    else if (_dustView.superview != nil)
    {
        TGMessageImageDustView *dustView = _dustView;
        _dustView = nil;
        if (animated)
        {
            [UIView animateWithDuration:0.2 animations:^
            {
                dustView.alpha = 0.0f;
            } completion:^(__unused BOOL finished)
            {
                [dustView removeFromSuperview];
            }];
        }
        else
            [dustView removeFromSuperview];
    }
}

- (void)setOverlayType:(int)overlayType animated:(bool)animated
{
    if (_overlayType != overlayType)
    {
        _overlayType = overlayType;
        [self _updateDustAnimated:animated];
        
        switch (_overlayType)
        {
            case TGMessageImageViewOverlayDownload:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setDownload];
                
                break;
            }
            case TGMessageImageViewOverlayPlay:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setPlay];
                
                break;
            }
            case TGMessageImageViewOverlayPlayMedia:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setPlayMedia];
                
                break;
            }
            case TGMessageImageViewOverlayPauseMedia:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setPauseMedia];
                
                break;
            }
            case TGMessageImageViewOverlaySecret:
            case TGMessageImageViewOverlaySecretViewed:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setSecret:_overlayType == TGMessageImageViewOverlaySecretViewed];
                
                break;
            }
            case TGMessageImageViewOverlaySecretViewOnce:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setSecretViewOnce];
                
                break;
            }
            case TGMessageImageViewOverlayProgress:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setProgress:_progress animated:false];
                
                break;
            }
            case TGMessageImageViewOverlayProgressNoCancel:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setProgress:_progress cancelEnabled:false animated:false];
                
                break;
            }
            case TGMessageImageViewOverlaySecretProgress:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setSecretProgress:_progress completeDuration:_completeDuration animated:false];
                
                break;
            }
            case TGMessageImageViewOverlayCompleted:
            {
                if (_buttonView.superview == nil)
                    [self addSubview:_buttonView];
                
                _buttonView.alpha = 1.0f;
                
                [_overlayView setCompletedAnimated:animated];
            
                break;
            }
            case TGMessageImageViewOverlayNone:
            default:
            {
                [_overlayView setNone];
                
                if (_buttonView.superview != nil)
                {
                    if (animated)
                    {
                        [UIView animateWithDuration:0.2 animations:^
                        {
                            _buttonView.alpha = 0.0f;
                        } completion:^(BOOL finished)
                        {
                            if (finished)
                                [_buttonView removeFromSuperview];
                        }];
                    }
                    else
                    {
                        [_buttonView removeFromSuperview];
                    }
                }
                
                break;
            }
        }
    }
}

- (void)setProgress:(CGFloat)progress
{
    [self setProgress:progress animated:false];
}

- (void)setProgress:(CGFloat)progress animated:(bool)animated
{
    if (ABS(_progress - progress) > FLT_EPSILON)
    {
        _progress = progress;
        
        if (_overlayType == TGMessageImageViewOverlayProgress)
            [_overlayView setProgress:progress animated:animated];
        else if (_overlayType == TGMessageImageViewOverlayProgressNoCancel)
            [_overlayView setProgress:progress cancelEnabled:false animated:animated];
    }
}

- (void)setSecretProgress:(CGFloat)progress completeDuration:(NSTimeInterval)completeDuration animated:(bool)animated
{
    if (ABS(_progress - progress) > FLT_EPSILON || ABS(completeDuration - _completeDuration) > DBL_EPSILON)
    {
        _progress = progress;
        _completeDuration = completeDuration;
        
        if (_overlayType == TGMessageImageViewOverlaySecretProgress)
            [_overlayView setSecretProgress:progress completeDuration:completeDuration animated:animated];
    }
}

- (void)setTimestampColor:(UIColor *)color
{
    _timestampColor = color;
    
    [_timestampView setTimestampColor:color];
    [_additionalDataView setTimestampColor:color];
}

- (void)setTimestampTextColor:(UIColor *)color
{
    _timestampTextColor = color;
    
    [_timestampView setTimestampTextColor:color];
    [_additionalDataView setTimestampTextColor:color];
}

- (void)setServiceTimestampStyle:(bool)serviceTimestampStyle
{
    _serviceTimestampStyle = serviceTimestampStyle;
    
    [_timestampView setServiceStyle:serviceTimestampStyle];
}

- (void)setTimestampHidden:(bool)timestampHidden
{
    _timestampView.alpha = timestampHidden ? 0.0f : 1.0f;
    _timestampView.hidden = timestampHidden;
    if (!timestampHidden)
        [_timestampView setNeedsDisplay];
}

- (void)setTimestampHidden:(bool)timestampHidden animated:(bool)animated
{
    if (animated)
    {
        if (_timestampView.hidden != timestampHidden)
        {
            _timestampView.hidden = false;
            _timestampView.alpha = timestampHidden ? 1.0f : 0.0f;
            
            [UIView animateWithDuration:0.2 animations:^
            {
                _timestampView.alpha = timestampHidden ? 0.0f : 1.0f;
            } completion:^(__unused BOOL finished)
            {
                _timestampView.hidden = timestampHidden;
            }];
        }
    }
    else
    {
        [self setTimestampHidden:timestampHidden];
    }
}

- (void)setTimestampPosition:(int)timestampPosition
{
    _timestampPosition = timestampPosition;
    [self _updateTimestampViewFrame];
}

- (void)setTimestampString:(NSString *)timestampString signatureString:(NSString *)signatureString displayCheckmarks:(bool)displayCheckmarks checkmarkValue:(int)checkmarkValue displayViews:(bool)displayViews viewsValue:(int)viewsValue animated:(bool)animated
{
    [_timestampView setTimestampString:timestampString signatureString:signatureString displayCheckmarks:displayCheckmarks checkmarkValue:checkmarkValue displayViews:displayViews viewsValue:viewsValue animated:animated];
    
    [self _updateTimestampViewFrame];
}

- (void)setAdditionalDataString:(NSString *)additionalDataString animated:(bool)animated
{
    if (additionalDataString.length != 0)
    {
        CGPoint position = CGPointMake(additionalDataLeftPadding + _additionalDataOffset.x, additionalDataTopPadding + _additionalDataOffset.y);
        if (_additionalDataPosition == TGMessageImageViewTimestampPositionLeftBottom)
            position = CGPointMake(0.0f, 194.0f);
        CGRect frame = CGRectMake(position.x, position.y, TGMessageImageAdditionalDataWidth, additionalDataHeight);
        
        if (_additionalDataView == nil)
            _additionalDataView = [[TGMessageImageAdditionalDataView alloc] initWithFrame:frame];
        else
            _additionalDataView.frame = frame;
    
        [_additionalDataView setTimestampColor:_timestampColor];
        [_additionalDataView setTimestampTextColor:_timestampTextColor];
        [_additionalDataView setBackdropArea:_additionalDataBackdropArea transitionDuration:0.0];
        [_additionalDataView setText:additionalDataString];
        
        if (_additionalDataView.superview == nil)
        {
            _additionalDataView.alpha = 0.0f;
            [self addSubview:_additionalDataView];
        }
        
        if (animated)
        {
            [UIView animateWithDuration:0.3 animations:^
            {
                _additionalDataView.alpha = 1.0f;
            }];
        }
        else
        {
            _additionalDataView.alpha = 1.0f;
        }
    }
    else
        [_additionalDataView removeFromSuperview];
}

- (void)setAdditionalDataPosition:(int)additionalDataPosition
{
    _additionalDataPosition = additionalDataPosition;
    
    if (additionalDataPosition == TGMessageImageViewTimestampPositionLeftBottom)
    {
        _additionalDataView.frame = CGRectMake(0.0f, self.frame.size.height - 16.0f, _additionalDataView.frame.size.width, _additionalDataView.frame.size.height);
    }
    else
    {
        _additionalDataView.frame = CGRectMake(additionalDataLeftPadding + _additionalDataOffset.x, additionalDataTopPadding + _additionalDataOffset.y, TGMessageImageAdditionalDataWidth, additionalDataHeight);
    }
}

- (void)setAdditionalDataOffset:(CGPoint)additionalDataOffset
{
    if (CGPointEqualToPoint(_additionalDataOffset, additionalDataOffset))
        return;
    
    _additionalDataOffset = additionalDataOffset;
    [self setAdditionalDataPosition:_additionalDataPosition];
}

- (void)setDisplayTimestampProgress:(bool)displayTimestampProgress
{
    [_timestampView setDisplayProgress:displayTimestampProgress];
}

- (void)setTimestampOffset:(CGPoint)timestampOffset
{
    _timestampOffset = timestampOffset;
    [self _updateTimestampViewFrame];
}

- (void)setTimestampUnlimitedWidth:(bool)unlimitedWidth
{
    if (_timestampUnlimitedWidth != unlimitedWidth)
    {
        _timestampUnlimitedWidth = unlimitedWidth;
        [self _updateTimestampViewFrame];
        [_timestampView updateProgressPosition];
    }
}

- (void)setIsBroadcast:(bool)isBroadcast
{
    [_timestampView setIsBroadcast:isBroadcast];
}

- (void)setDetailStrings:(NSArray *)detailStrings detailStringsEdgeInsets:(UIEdgeInsets)detailStringsEdgeInsets animated:(bool)animated
{
    [_timestampView setTransparent:detailStrings.count != 0];
    
    _detailStringsEdgeInsets = detailStringsEdgeInsets;
    
    if (detailStrings.count == 0)
    {
        [_detailStringsBackground removeFromSuperview];
        [_detailStringLabel1 removeFromSuperview];
        [_detailStringLabel2 removeFromSuperview];
    }
    else
    {
        if (_detailStringsBackground == nil)
        {
            static UIImage *backgroundImage = nil;
            static dispatch_once_t onceToken;
            dispatch_once(&onceToken, ^
            {
                CGFloat diameter = 26.0f;
                UIGraphicsBeginImageContextWithOptions(CGSizeMake(diameter, diameter / 2 + 1), false, 0.0f);
                CGContextRef context = UIGraphicsGetCurrentContext();
                
                CGContextSetFillColorWithColor(context, UIColorRGBA(0x000000, 0.5f).CGColor);
                CGContextFillEllipseInRect(context, CGRectMake(0.0f, -diameter / 2, diameter, diameter));
                
                backgroundImage = [UIGraphicsGetImageFromCurrentImageContext() stretchableImageWithLeftCapWidth:(NSInteger)(diameter / 2) topCapHeight:1];
                UIGraphicsEndImageContext();
            });
            _detailStringsBackground = [[UIImageView alloc] initWithImage:backgroundImage];
        }
        
        if (_detailStringsBackground.superview == nil)
        {
            _detailStringsBackground.alpha = 0.0f;
            [self insertSubview:_detailStringsBackground belowSubview:_timestampView];
        }
        
        CGFloat height = 41.0f;
        
        _detailStringsBackground.frame = CGRectMake(_detailStringsEdgeInsets.left, self.frame.size.height - height - _detailStringsEdgeInsets.bottom + 1, self.frame.size.width - _detailStringsEdgeInsets.left - _detailStringsEdgeInsets.right, height);
        
        if (_detailStringLabel1 == nil)
        {
            _detailStringLabel1 = [[UILabel alloc] init];
            _detailStringLabel1.backgroundColor = [UIColor clearColor];
            _detailStringLabel1.textColor = [UIColor whiteColor];
            _detailStringLabel1.font = TGSystemFontOfSize(13.0f);
            
            _detailStringLabel1.text = @" ";
            [_detailStringLabel1 sizeToFit];
        }
        
        if (_detailStringLabel1.superview == nil)
        {
            _detailStringLabel1.alpha = 0.0f;
            [self addSubview:_detailStringLabel1];
        }
        
        _detailStringLabel1.text = detailStrings[0];
        
        _detailStringLabel1.frame = CGRectMake(12.0f, _detailStringsBackground.frame.origin.y + 4.0f, self.frame.size.width - 30.0f, _detailStringLabel1.frame.size.height);
        
        if (detailStrings.count >= 2)
        {
            if (_detailStringLabel2 == nil)
            {
                _detailStringLabel2 = [[UILabel alloc] init];
                _detailStringLabel2.backgroundColor = [UIColor clearColor];
                _detailStringLabel2.textColor = [UIColor whiteColor];
                _detailStringLabel2.font = TGSystemFontOfSize(12.0f);
                
                _detailStringLabel2.text = @" ";
                [_detailStringLabel2 sizeToFit];
            }
            
            if (_detailStringLabel2.superview == nil)
            {
                _detailStringLabel2.alpha = 0.0f;
                [self addSubview:_detailStringLabel2];
            }
            
            _detailStringLabel2.text = detailStrings[1];
            
            _detailStringLabel2.frame = CGRectMake(12.0f, _detailStringsBackground.frame.origin.y + 20.0f, self.frame.size.width - 24.0f - 60.0f, _detailStringLabel2.frame.size.height);
        }
        else
            [_detailStringLabel2 removeFromSuperview];
        
        if (animated)
        {
            [UIView animateWithDuration:0.3 animations:^
            {
                _detailStringsBackground.alpha = 1.0f;
                _detailStringLabel1.alpha = 1.0f;
                _detailStringLabel2.alpha = 1.0f;
            }];
        }
        else
        {
            _detailStringsBackground.alpha = 1.0f;
            _detailStringLabel1.alpha = 1.0f;
            _detailStringLabel2.alpha = 1.0f;
        }
    }
}

- (void)actionButtonPressed
{
    TGMessageImageViewActionType action = TGMessageImageViewActionDownload;
    
    switch (_overlayType)
    {
        case TGMessageImageViewOverlayDownload:
        {
            action = TGMessageImageViewActionDownload;
            break;
        }
        case TGMessageImageViewOverlayProgress:
        {
            action = TGMessageImageViewActionCancelDownload;
            break;
        }
        case TGMessageImageViewOverlayPlay:
        {
            action = TGMessageImageViewActionPlay;
            break;
        }
        case TGMessageImageViewOverlaySecret:
        {
            action = TGMessageImageViewActionSecret;
            break;
        }
        case TGMessageImageViewOverlaySecretViewed:
        case TGMessageImageViewOverlaySecretViewOnce:
        {
            action = TGMessageImageViewActionSecret;
            break;
        }
        default:
            break;
    }
    
    id<TGMessageImageViewDelegate> delegate = _delegate;
    if ([delegate respondsToSelector:@selector(messageImageViewActionButtonPressed:withAction:)])
        [delegate messageImageViewActionButtonPressed:self withAction:action];
}

- (CGRect)_videoFrame
{
    CGRect frame = self.bounds;
    frame.origin.x += _inlineVideoInsets.left;
    frame.origin.y += _inlineVideoInsets.top;
    frame.size.width -= _inlineVideoInsets.left + _inlineVideoInsets.right;
    frame.size.height -= _inlineVideoInsets.top + _inlineVideoInsets.bottom;
    return frame;
}

- (void)setVideoPathSignal:(SSignal *)signal {
    if (signal == nil)
    {
        [self hideVideo];
        return;
    }
    if (_inlineVideoView == nil) {
        _inlineVideoView = [[TGInlineVideoView alloc] initWithFrame:[self _videoFrame]];
        _inlineVideoView.cornerRadius = _inlineVideoCornerRadius;
        _inlineVideoView.position = _inlineVideoPosition;
        _inlineVideoView.videoSize = _inlineVideoSize;
        [self insertSubview:_inlineVideoView atIndex:0];
    }
    [_inlineVideoView setVideoPathSignal:signal];
}

- (void)showVideo
{
    _inlineVideoView.hidden = false;
}

- (void)hideVideo
{
    [_inlineVideoView setVideoPathSignal:nil];
    [_inlineVideoView willBecomeRecycled];
    [_inlineVideoView removeFromSuperview];
    _inlineVideoView = nil;
}

- (void)setInlineVideoInsets:(UIEdgeInsets)inlineVideoInsets {
    _inlineVideoInsets = inlineVideoInsets;
    
    CGRect bounds = self.bounds;
    bounds.origin.x += _inlineVideoInsets.left;
    bounds.origin.y += _inlineVideoInsets.top;
    bounds.size.width -= _inlineVideoInsets.left + _inlineVideoInsets.right;
    bounds.size.height -= _inlineVideoInsets.top + _inlineVideoInsets.bottom;
    _inlineVideoView.frame = bounds;
}

- (void)setInlineVideoCornerRadius:(CGFloat)inlineVideoCornerRadius
{
    _inlineVideoCornerRadius = inlineVideoCornerRadius;
    
    _inlineVideoView.cornerRadius = inlineVideoCornerRadius;
}

- (void)setInlineVideoPosition:(int)inlineVideoPosition
{
    _inlineVideoPosition = inlineVideoPosition;
    
    _inlineVideoView.position = inlineVideoPosition;
}

- (void)setVideoView:(TGModernGalleryVideoView *)videoView
{
    if (videoView != nil && _videoView == videoView && _videoViewWrapper != nil && videoView.superview == _videoViewWrapper)
        return;
    
    if (_videoView != nil && _videoView.superview == _videoViewWrapper)
    {
        [_videoView removeFromSuperview];
        _videoView = nil;
    }
    
    _videoView = videoView;

    if (videoView == nil)
    {
        [_videoViewWrapper removeFromSuperview];
        _videoViewWrapper = nil;
        return;
    }
    
    if (_videoViewWrapper == nil)
    {
        _videoViewWrapper = [[UIView alloc] initWithFrame:[self _videoFrame]];
        _videoViewWrapper.clipsToBounds = true;
        _videoViewWrapper.layer.cornerRadius = _inlineVideoCornerRadius;
        if (_inlineVideoView)
            [self insertSubview:_videoViewWrapper aboveSubview:_inlineVideoView];
        else
            [self insertSubview:_videoViewWrapper atIndex:0];
    }
    
    _videoView.frame = CGRectInset(_videoViewWrapper.bounds, -2.0f, -2.0f);
    [_videoViewWrapper addSubview:_videoView];
}

@end

@implementation TGMessageImageViewContainer

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _imageView = [[TGMessageImageView alloc] initWithFrame:(CGRect){CGPointZero, frame.size}];
        _imageView.userInteractionEnabled = true;
        [self addSubview:_imageView];
        
        _timestampView = [[TGMessageImageViewTimestampView alloc] initWithFrame:CGRectMake(frame.size.width - timestampWidth - timestampRightPadding, frame.size.height - timestampHeight - timestampBottomPadding, timestampWidth, timestampHeight)];
        _timestampView.userInteractionEnabled = false;
        [self addSubview:_timestampView];
        _imageView.timestampView = _timestampView;
    }
    return self;
}

- (void)setFrame:(CGRect)frame
{
    [super setFrame:frame];
    
    _imageView.frame = (CGRect){CGPointZero, frame.size};
}

- (void)setCutoutImage:(UIImage *)cutoutImage frame:(CGRect)cutoutFrame
{
    if (cutoutImage == nil)
    {
        if (_cutoutView != nil)
        {
            [_cutoutView removeFromSuperview];
            _cutoutView = nil;
            self.clipsToBounds = false;
        }
        return;
    }
    
    if (_cutoutView == nil)
    {
        _cutoutView = [[UIImageView alloc] initWithFrame:cutoutFrame];
        [self addSubview:_cutoutView];
        self.clipsToBounds = true;
    }
    if (_cutoutView.image != cutoutImage)
        _cutoutView.image = cutoutImage;
    _cutoutView.frame = cutoutFrame;
}

- (void)insertHighlightView:(UIView *)highlightView
{
    if (_cutoutView != nil)
        [self insertSubview:highlightView belowSubview:_cutoutView];
    else
        [self addSubview:highlightView];
}

- (void)setViewIdentifier:(NSString *)viewIdentifier
{
    [_imageView setViewIdentifier:viewIdentifier];
}

- (NSString *)viewIdentifier
{
    return [_imageView viewIdentifier];
}

- (void)setViewStateIdentifier:(NSString *)viewStateIdentifier
{
    [_imageView setViewStateIdentifier:viewStateIdentifier];
}

- (NSString *)viewStateIdentifier
{
    return _imageView.viewStateIdentifier;
}

- (void)willBecomeRecycled
{
    [_imageView willBecomeRecycled];
}

- (UIImage *)transitionImage
{
    UIGraphicsBeginImageContextWithOptions(self.frame.size, false, 0.0f);
    CGContextRef context = UIGraphicsGetCurrentContext();
    [_imageView.image drawInRect:_imageView.frame blendMode:kCGBlendModeCopy alpha:1.0f];
    if (_cutoutView != nil)
        [_cutoutView.image drawInRect:_cutoutView.frame blendMode:kCGBlendModeDestinationOut alpha:1.0f];
    CGContextTranslateCTM(context, _timestampView.frame.origin.x, _timestampView.frame.origin.y);
    
    if (!_imageView.timestampUnlimitedWidth && (_cutoutView == nil || !_timestampView.hidden))
        [_timestampView.layer renderInContext:context];
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    
    return image;
}

- (bool)hasComplexTransition
{
    return !CGSizeEqualToSize(_imageView.inlineVideoSize, CGSizeZero);
}

- (TGModernGalleryComplexTransitionDescription *)complexTransitionDescription
{
    UIGraphicsBeginImageContextWithOptions(CGRectInset(self.frame, _imageView.inlineVideoInsets.left, _imageView.inlineVideoInsets.top).size, false, 0.0f);
    
    CGContextRef context = UIGraphicsGetCurrentContext();
    CGContextTranslateCTM(context, _timestampView.frame.origin.x - _imageView.inlineVideoInsets.left, _timestampView.frame.origin.y - _imageView.inlineVideoInsets.top);
    [_timestampView.layer renderInContext:context];
    
    UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
    UIGraphicsEndImageContext();
    
    TGModernGalleryComplexTransitionDescription *description = [[TGModernGalleryComplexTransitionDescription alloc] init];
    description.overlayImage = image;
    description.insets = _imageView.inlineVideoInsets;
    description.cornerRadius = 21.0f;
    
    return description;
}

@end
