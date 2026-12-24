#import "TGOnegramCurrentGlassPreviewCollectionItem.h"

#import <QuartzCore/QuartzCore.h>

#import "../OnegramUI/Current/OGCurrentAnimation.h"
#import "../OnegramUI/Current/OGCurrentGlassView.h"

#import "TGCollectionItemView.h"
#import "TGCurrentStyle.h"
#import "TGPresentation.h"

static const CGFloat TGOnegramCurrentGlassPreviewHeight = 156.0f;
static const CGFloat TGOnegramCurrentGlassPreviewInset = 12.0f;
static const CGFloat TGOnegramCurrentGlassBarHeight = 64.0f;
static const CGFloat TGOnegramCurrentGlassBarInset = 4.0f;
static const CGFloat TGOnegramCurrentGlassButtonSide = 48.0f;
static const CGFloat TGOnegramCurrentGlassSpacing = 8.0f;
static const NSUInteger TGOnegramCurrentGlassSlotCount = 4;
static const NSTimeInterval TGOnegramCurrentGlassStepInterval = 1.4;
static const NSTimeInterval TGOnegramCurrentGlassStepDuration = 0.4;
static const NSTimeInterval TGOnegramCurrentGlassScrollDuration = 9.0;
static const CGFloat TGOnegramCurrentGlassBubbleHeight = 30.0f;
static const CGFloat TGOnegramCurrentGlassBubbleSpacing = 8.0f;
static const NSUInteger TGOnegramCurrentGlassBubbleCount = 8;

@interface TGOnegramCurrentGlassPreviewCollectionItemView : TGCollectionItemView
{
    UIView *_sceneView;
    CALayer *_contentLayer;
    OGCurrentGlassView *_barView;
    OGCurrentGlassView *_lensView;
    OGCurrentGlassView *_buttonView;
    NSTimer *_stepTimer;
    NSUInteger _selectedSlot;
    CGFloat _contentWidth;
}

@end

@implementation TGOnegramCurrentGlassPreviewCollectionItemView

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _sceneView = [[UIView alloc] init];
        _sceneView.clipsToBounds = true;
        _sceneView.layer.cornerRadius = 12.0f;
        [self addSubview:_sceneView];

        _contentLayer = [[CALayer alloc] init];
        [_sceneView.layer addSublayer:_contentLayer];

        _barView = [[OGCurrentGlassView alloc] init];
        _barView.userInteractionEnabled = false;
        [_sceneView addSubview:_barView];

        _lensView = [[OGCurrentGlassView alloc] init];
        _lensView.tint = OGCurrentGlassTintCustom;
        [_barView.contentView addSubview:_lensView];

        _buttonView = [[OGCurrentGlassView alloc] init];
        _buttonView.userInteractionEnabled = false;
        [_sceneView addSubview:_buttonView];
    }
    return self;
}

- (void)dealloc
{
    [_stepTimer invalidate];
}

- (void)setPresentation:(TGPresentation *)presentation
{
    [super setPresentation:presentation];
    _contentWidth = 0.0f;
    [self applyStyle];
    [self setNeedsLayout];
}

- (void)applyStyle
{
    bool dark = self.presentation.pallete.isDark;
    _sceneView.backgroundColor = dark ? [UIColor colorWithWhite:0.07f alpha:1.0f] : [UIColor colorWithRed:0.86f green:0.91f blue:0.96f alpha:1.0f];
    _lensView.customTintColor = dark ? [UIColor colorWithWhite:1.0f alpha:0.12f] : [UIColor colorWithWhite:0.0f alpha:0.06f];
    for (OGCurrentGlassView *glassView in @[_barView, _lensView, _buttonView])
        [TGCurrentStyle configureGlassView:glassView dark:dark];
}

- (void)didMoveToWindow
{
    [super didMoveToWindow];
    [_stepTimer invalidate];
    _stepTimer = nil;
    if (self.window == nil)
        return;
    [self applyStyle];
    _stepTimer = [NSTimer timerWithTimeInterval:TGOnegramCurrentGlassStepInterval target:self selector:@selector(stepTimerFired) userInfo:nil repeats:true];
    [[NSRunLoop mainRunLoop] addTimer:_stepTimer forMode:NSRunLoopCommonModes];
    [self startScrolling];
}

- (void)stepTimerFired
{
    if (self.window == nil)
    {
        [_stepTimer invalidate];
        _stepTimer = nil;
        return;
    }
    _selectedSlot = (_selectedSlot + 1) % TGOnegramCurrentGlassSlotCount;
    OGCurrentTransitionLayerValue(_lensView.layer, @"position", [NSValue valueWithCGPoint:[self lensCenterForSlot:_selectedSlot]], TGOnegramCurrentGlassStepDuration, OGCurrentCurveSpring, nil);
}

- (CGRect)lensFrameForSlot:(NSUInteger)slot
{
    CGRect bounds = _barView.bounds;
    CGFloat slotWidth = (bounds.size.width - TGOnegramCurrentGlassBarInset * 2.0f) / (CGFloat)TGOnegramCurrentGlassSlotCount;
    return CGRectMake(TGOnegramCurrentGlassBarInset + slotWidth * (CGFloat)slot, TGOnegramCurrentGlassBarInset, slotWidth, bounds.size.height - TGOnegramCurrentGlassBarInset * 2.0f);
}

- (CGPoint)lensCenterForSlot:(NSUInteger)slot
{
    CGRect frame = [self lensFrameForSlot:slot];
    return CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
}

- (NSArray *)bubbleColors
{
    UIColor *accent = self.presentation.pallete.accentColor;
    if (accent == nil)
        accent = [UIColor colorWithRed:0.0f green:0.48f blue:1.0f alpha:1.0f];
    bool dark = self.presentation.pallete.isDark;
    UIColor *incoming = dark ? [UIColor colorWithWhite:0.17f alpha:1.0f] : [UIColor whiteColor];
    return @[incoming, accent, [UIColor colorWithRed:1.0f green:0.58f blue:0.0f alpha:1.0f], incoming, [UIColor colorWithRed:0.2f green:0.78f blue:0.35f alpha:1.0f], accent, incoming, [UIColor colorWithRed:0.69f green:0.32f blue:0.87f alpha:1.0f]];
}

- (void)rebuildContentForWidth:(CGFloat)width
{
    _contentWidth = width;
    for (CALayer *sublayer in [_contentLayer.sublayers copy])
        [sublayer removeFromSuperlayer];

    NSArray *colors = [self bubbleColors];
    CGFloat period = (TGOnegramCurrentGlassBubbleHeight + TGOnegramCurrentGlassBubbleSpacing) * (CGFloat)TGOnegramCurrentGlassBubbleCount;
    for (NSUInteger copy = 0; copy < 2; copy++)
    {
        for (NSUInteger index = 0; index < TGOnegramCurrentGlassBubbleCount; index++)
        {
            bool outgoing = index % 2 == 1;
            CGFloat bubbleWidth = CGFloor(width * (outgoing ? 0.52f : 0.64f)) - (CGFloat)((index * 23) % 40);
            CGFloat y = period * (CGFloat)copy + (TGOnegramCurrentGlassBubbleHeight + TGOnegramCurrentGlassBubbleSpacing) * (CGFloat)index + TGOnegramCurrentGlassBubbleSpacing;
            CALayer *bubble = [[CALayer alloc] init];
            bubble.frame = CGRectMake(outgoing ? width - TGOnegramCurrentGlassPreviewInset - bubbleWidth : TGOnegramCurrentGlassPreviewInset, y, bubbleWidth, TGOnegramCurrentGlassBubbleHeight);
            bubble.cornerRadius = TGOnegramCurrentGlassBubbleHeight * 0.5f;
            bubble.backgroundColor = ((UIColor *)colors[index % colors.count]).CGColor;
            [_contentLayer addSublayer:bubble];
        }
    }
    [CATransaction begin];
    [CATransaction setDisableActions:true];
    _contentLayer.frame = CGRectMake(0.0f, 0.0f, width, period * 2.0f);
    [CATransaction commit];
    [self startScrolling];
}

- (void)startScrolling
{
    if (_contentWidth <= 0.0f)
        return;
    CGFloat period = _contentLayer.bounds.size.height * 0.5f;
    CGFloat positionY = _contentLayer.position.y;
    CAAnimation *scroll = OGCurrentMakeAnimation(@"position.y", [NSNumber numberWithDouble:positionY], [NSNumber numberWithDouble:positionY - period], TGOnegramCurrentGlassScrollDuration, OGCurrentCurveLinear, false);
    scroll.repeatCount = HUGE_VALF;
    [_contentLayer addAnimation:scroll forKey:@"scroll"];
}

- (void)layoutSubviews
{
    [super layoutSubviews];

    CGRect contentFrame = [self classicIOS6GroupedFrame];
    CGRect sceneFrame = CGRectInset(contentFrame, TGOnegramCurrentGlassPreviewInset, TGOnegramCurrentGlassPreviewInset);
    _sceneView.frame = sceneFrame;
    if (_contentWidth != sceneFrame.size.width)
        [self rebuildContentForWidth:sceneFrame.size.width];

    CGFloat barY = sceneFrame.size.height - TGOnegramCurrentGlassBarHeight - TGOnegramCurrentGlassPreviewInset;
    CGFloat barWidth = sceneFrame.size.width - TGOnegramCurrentGlassPreviewInset * 2.0f - TGOnegramCurrentGlassButtonSide - TGOnegramCurrentGlassSpacing;
    _barView.frame = CGRectMake(TGOnegramCurrentGlassPreviewInset, barY, barWidth, TGOnegramCurrentGlassBarHeight);
    _buttonView.frame = CGRectMake(CGRectGetMaxX(_barView.frame) + TGOnegramCurrentGlassSpacing, barY + (TGOnegramCurrentGlassBarHeight - TGOnegramCurrentGlassButtonSide) * 0.5f, TGOnegramCurrentGlassButtonSide, TGOnegramCurrentGlassButtonSide);

    [_lensView.layer removeAnimationForKey:@"position"];
    _lensView.frame = [self lensFrameForSlot:_selectedSlot];
}

@end

@implementation TGOnegramCurrentGlassPreviewCollectionItem

- (instancetype)init
{
    self = [super init];
    if (self != nil)
    {
        self.highlightable = false;
        self.selectable = false;
    }
    return self;
}

- (Class)itemViewClass
{
    return [TGOnegramCurrentGlassPreviewCollectionItemView class];
}

- (CGSize)itemSizeForContainerSize:(CGSize)containerSize
{
    return CGSizeMake(containerSize.width, TGOnegramCurrentGlassPreviewHeight);
}

@end
