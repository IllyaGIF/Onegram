#import "TGMessagesTypingIndicatorView.h"

#import <QuartzCore/QuartzCore.h>

#import "../submodules/LegacyComponents/LegacyComponents/LegacyComponents.h"

#import "TGMessageViewModel.h"
#import "TGMessagesStyle.h"

static const CGFloat TGMessagesTypingIndicatorWidth = 78.5f;
static const CGFloat TGMessagesTypingIndicatorHeight = 38.75f;
static const CGFloat TGMessagesTypingBubbleHeight = 35.0f;
static const CGFloat TGMessagesTypingTranscriptInset = 5.0f;
static const NSTimeInterval TGMessagesTypingGrowDuration = 0.4;
static const NSTimeInterval TGMessagesTypingShrinkDuration = 0.25;
static const NSTimeInterval TGMessagesTypingPulseDelay = 0.52;
static const NSTimeInterval TGMessagesTypingDotDuration = 0.5;
static const NSTimeInterval TGMessagesTypingDotDelay = 0.25;

typedef struct
{
    CGPoint position;
    CGPoint anchorPoint;
    CGSize size;
    CGPoint travel;
    NSTimeInterval growDelay;
    NSTimeInterval pulseDelay;
    NSTimeInterval pulseDuration;
    CGFloat pulseScale;
} TGMessagesTypingBubble;

static const TGMessagesTypingBubble TGMessagesTypingBubbles[] = {
    {{2.0f, 35.0f}, {0.318f, 0.318f}, {5.5f, 5.5f}, {5.5f, -2.5f}, 0.0, 0.25, 0.7, 1.15f},
    {{9.0f, 27.5f}, {0.326f, 0.37f}, {11.5f, 11.5f}, {5.0f, 3.0f}, 0.065, 0.315, 0.9, 1.1f},
    {{18.0f, 9.5f}, {0.185f, 0.28f}, {57.5f, 35.0f}, {5.0f, -6.0f}, 0.12, 0.37, 1.9, 1.03f}
};

static const NSUInteger TGMessagesTypingBubbleCount = sizeof(TGMessagesTypingBubbles) / sizeof(TGMessagesTypingBubbles[0]);

@interface TGMessagesTypingIndicatorView ()
{
    NSArray *_bubbleLayers;
    NSArray *_dotLayers;
    void (^_completion)(void);
}

@end

@implementation TGMessagesTypingIndicatorView

+ (CGFloat)reservedHeight
{
    const TGMessageViewModelLayoutConstants *constants = TGGetMessageViewModelLayoutConstants();
    return constants->topInset + TGMessagesTypingBubbleHeight + constants->bottomInset;
}

+ (CGRect)frameForContainerWidth:(CGFloat)containerWidth
{
    const TGMessageViewModelLayoutConstants *constants = TGGetMessageViewModelLayoutConstants();
    CGFloat bubbleTop = TGMessagesTypingTranscriptInset - constants->topInset;
    return CGRectMake(containerWidth - constants->leftInset - TGMessagesTypingIndicatorWidth, bubbleTop - TGMessagesTypingIndicatorHeight, TGMessagesTypingIndicatorWidth, TGMessagesTypingIndicatorHeight);
}

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        self.userInteractionEnabled = false;

        NSMutableArray *bubbleLayers = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < TGMessagesTypingBubbleCount; index++)
        {
            TGMessagesTypingBubble bubble = TGMessagesTypingBubbles[index];
            CALayer *layer = [CALayer layer];
            layer.backgroundColor = UIColorRGB(0xe5e5ea).CGColor;
            layer.cornerRadius = bubble.size.height / 2.0f;
            layer.anchorPoint = bubble.anchorPoint;
            layer.position = bubble.position;
            layer.bounds = CGRectMake(0.0f, 0.0f, bubble.size.width, bubble.size.height);
            [self.layer addSublayer:layer];
            [bubbleLayers addObject:layer];
        }
        _bubbleLayers = bubbleLayers;

        NSMutableArray *dotLayers = [[NSMutableArray alloc] init];
        for (NSUInteger index = 0; index < 3; index++)
        {
            CALayer *layer = [CALayer layer];
            layer.backgroundColor = [UIColor colorWithRed:0.2f green:0.2f blue:0.2f alpha:1.0f].CGColor;
            layer.cornerRadius = 4.25f;
            layer.frame = CGRectMake(12.0f + index * 12.5f, 13.5f, 8.5f, 8.5f);
            layer.opacity = 0.2f;
            [[bubbleLayers lastObject] addSublayer:layer];
            [dotLayers addObject:layer];
        }
        _dotLayers = dotLayers;
    }
    return self;
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    if (self.window != nil && _completion == nil)
    {
        [self addDotAnimations];
        [self addPulseAnimationsWithDelay:0.0];
    }
}

- (void)addDotAnimations
{
    CFTimeInterval currentTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    [_dotLayers enumerateObjectsUsingBlock:^(CALayer *layer, NSUInteger index, __unused BOOL *stop)
    {
        CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"opacity"];
        animation.fromValue = @(0.2f);
        animation.toValue = @(0.45f);
        animation.duration = TGMessagesTypingDotDuration;
        animation.beginTime = currentTime + index * TGMessagesTypingDotDelay;
        animation.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.75673f :0.015306f :0.58f :1.0f];
        animation.autoreverses = true;
        animation.repeatCount = HUGE_VALF;
        animation.fillMode = kCAFillModeBoth;
        [layer addAnimation:animation forKey:@"opacity"];
    }];
}

- (void)addPulseAnimationsWithDelay:(NSTimeInterval)delay
{
    CFTimeInterval currentTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    [_bubbleLayers enumerateObjectsUsingBlock:^(CALayer *layer, NSUInteger index, __unused BOOL *stop)
    {
        TGMessagesTypingBubble bubble = TGMessagesTypingBubbles[index];
        CAKeyframeAnimation *animation = [CAKeyframeAnimation animationWithKeyPath:@"transform.scale"];
        animation.values = @[@(1.0f), @(bubble.pulseScale), @(1.0f)];
        animation.duration = bubble.pulseDuration;
        animation.beginTime = currentTime + delay + bubble.pulseDelay;
        animation.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        animation.autoreverses = true;
        animation.repeatCount = HUGE_VALF;
        [layer addAnimation:animation forKey:@"pulse"];
    }];
}

- (void)addTravelAnimationToLayer:(CALayer *)layer bubble:(TGMessagesTypingBubble)bubble beginTime:(CFTimeInterval)beginTime duration:(NSTimeInterval)duration verticalTimingFunction:(CAMediaTimingFunction *)verticalTimingFunction
{
    CAKeyframeAnimation *horizontal = [CAKeyframeAnimation animationWithKeyPath:@"position.x"];
    horizontal.values = @[@(bubble.position.x), @(bubble.position.x + bubble.travel.x), @(bubble.position.x)];
    horizontal.duration = duration;
    horizontal.beginTime = beginTime;
    horizontal.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.25f :0.1f :0.25f :1.0f];
    [layer addAnimation:horizontal forKey:@"horizontalTravel"];

    CAKeyframeAnimation *vertical = [CAKeyframeAnimation animationWithKeyPath:@"position.y"];
    vertical.values = @[@(bubble.position.y), @(bubble.position.y + bubble.travel.y), @(bubble.position.y)];
    vertical.duration = duration;
    vertical.beginTime = beginTime;
    vertical.timingFunction = verticalTimingFunction;
    [layer addAnimation:vertical forKey:@"verticalTravel"];
}

- (void)startAnimating:(bool)animated
{
    _completion = nil;
    for (CALayer *layer in _bubbleLayers)
        [layer removeAllAnimations];
    [self addDotAnimations];
    [self addPulseAnimationsWithDelay:animated ? TGMessagesTypingPulseDelay : 0.0];
    if (!animated)
        return;

    CFTimeInterval currentTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    [_bubbleLayers enumerateObjectsUsingBlock:^(CALayer *layer, NSUInteger index, __unused BOOL *stop)
    {
        TGMessagesTypingBubble bubble = TGMessagesTypingBubbles[index];
        CFTimeInterval beginTime = currentTime + bubble.growDelay;
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @(0.0f);
        scale.toValue = @(1.0f);
        scale.duration = TGMessagesTypingGrowDuration;
        scale.beginTime = beginTime;
        scale.fillMode = kCAFillModeBackwards;
        scale.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.25f :0.1f :0.25f :1.0f];
        [layer addAnimation:scale forKey:@"grow"];

        bool largest = index == TGMessagesTypingBubbleCount - 1;
        CAMediaTimingFunction *verticalTimingFunction = largest ? [CAMediaTimingFunction functionWithControlPoints:0.20918f :0.25816f :0.56122f :0.95408f] : [CAMediaTimingFunction functionWithControlPoints:0.33163f :0.1f :0.56122f :0.95408f];
        [self addTravelAnimationToLayer:layer bubble:bubble beginTime:beginTime duration:TGMessagesTypingGrowDuration verticalTimingFunction:verticalTimingFunction];
    }];
}

- (void)stopAnimatingWithCompletion:(void (^)(void))completion
{
    _completion = [completion copy];
    for (CALayer *layer in _dotLayers)
    {
        [layer removeAllAnimations];
        layer.opacity = 0.45f;
    }

    CFTimeInterval currentTime = [self.layer convertTime:CACurrentMediaTime() fromLayer:nil];
    [_bubbleLayers enumerateObjectsUsingBlock:^(CALayer *layer, NSUInteger index, __unused BOOL *stop)
    {
        [layer removeAllAnimations];
        CABasicAnimation *scale = [CABasicAnimation animationWithKeyPath:@"transform.scale"];
        scale.fromValue = @(1.0f);
        scale.toValue = @(0.0f);
        scale.duration = TGMessagesTypingShrinkDuration;
        scale.beginTime = currentTime;
        scale.fillMode = kCAFillModeForwards;
        scale.removedOnCompletion = false;
        scale.timingFunction = [CAMediaTimingFunction functionWithControlPoints:0.25f :0.1f :0.25f :1.0f];
        if (index == TGMessagesTypingBubbleCount - 1)
            scale.delegate = (id)self;
        [layer addAnimation:scale forKey:@"shrink"];
        [self addTravelAnimationToLayer:layer bubble:TGMessagesTypingBubbles[index] beginTime:currentTime duration:TGMessagesTypingShrinkDuration verticalTimingFunction:[CAMediaTimingFunction functionWithControlPoints:0.20918f :0.25816f :0.56122f :0.95408f]];
    }];
}

- (void)animationDidStop:(CAAnimation *)__unused animation finished:(BOOL)__unused finished
{
    void (^completion)(void) = _completion;
    _completion = nil;
    if (completion != nil)
        completion();
}

@end
