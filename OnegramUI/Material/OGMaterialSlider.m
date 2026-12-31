#import "OGMaterialSlider.h"

#import "../../OnegramPlatform/OGPlatformGraphics.h"
#import "../../OnegramPlatform/OGPlatformMaterial.h"
#import "../../OnegramPlatform/OGPlatformVersion.h"

static const CGFloat OGMaterialSliderTouchSide = 28.0f;
static const CGFloat OGMaterialSliderEdgeInset = 1.5f;
static const CGFloat OGMaterialSliderInactiveOpacity = 0.24f;

@interface OGMaterialSliderTrackView : UIView

@property (nonatomic) CGFloat handleX;
@property (nonatomic) BOOL pressed;
@property (nonatomic, strong) UIColor *activeColor;
@property (nonatomic, strong) UIColor *inactiveColor;

@end

@implementation OGMaterialSliderTrackView

- (void)drawRect:(CGRect)__unused rect
{
    OGPlatformDrawMaterialSlider(UIGraphicsGetCurrentContext(), self.bounds, _handleX, _pressed, 0, _activeColor, _inactiveColor);
}

@end

@interface OGMaterialSlider ()
{
    OGMaterialSliderTrackView *_trackView;
    BOOL _pressed;
}

@end

@implementation OGMaterialSlider

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (self != nil)
    {
        _trackView = [[OGMaterialSliderTrackView alloc] initWithFrame:self.bounds];
        _trackView.backgroundColor = [UIColor clearColor];
        _trackView.opaque = NO;
        _trackView.userInteractionEnabled = NO;
        _trackView.contentMode = UIViewContentModeRedraw;
        [self setActiveColor:[UIColor colorWithRed:0.2f green:0.565f blue:0.925f alpha:1.0f] inactiveColor:nil];

        UIImage *touchImage = OGPlatformRenderImage(CGSizeMake(OGMaterialSliderTouchSide, OGMaterialSliderTouchSide), OGPlatformScreenScale(), NO, ^(__unused CGContextRef context) {});
        UIImage *trackImage = OGPlatformRenderImage(CGSizeMake(1.0f, 1.0f), OGPlatformScreenScale(), NO, ^(__unused CGContextRef context) {});
        [self setThumbImage:touchImage forState:UIControlStateNormal];
        [self setThumbImage:touchImage forState:UIControlStateHighlighted];
        [self setMinimumTrackImage:trackImage forState:UIControlStateNormal];
        [self setMaximumTrackImage:trackImage forState:UIControlStateNormal];
        [self addSubview:_trackView];
    }
    return self;
}

- (void)setActiveColor:(UIColor *)activeColor inactiveColor:(UIColor *)inactiveColor
{
    if (activeColor == nil)
        return;
    _trackView.activeColor = activeColor;
    _trackView.inactiveColor = inactiveColor ?: [activeColor colorWithAlphaComponent:OGMaterialSliderInactiveOpacity];
    [_trackView setNeedsDisplay];
}

- (void)setMinimumTrackTintColor:(UIColor *)color
{
    [self setActiveColor:color inactiveColor:nil];
}

- (CGRect)thumbRectForBounds:(CGRect)bounds trackRect:(CGRect)__unused trackRect value:(float)value
{
    float range = self.maximumValue - self.minimumValue;
    CGFloat fraction = range > FLT_EPSILON ? (CGFloat)((value - self.minimumValue) / range) : 0.0f;
    CGFloat centerX = CGRectGetMinX(bounds) + OGMaterialSliderEdgeInset + (bounds.size.width - OGMaterialSliderEdgeInset * 2.0f) * fraction;
    return CGRectMake(centerX - OGMaterialSliderTouchSide * 0.5f, CGRectGetMidY(bounds) - OGMaterialSliderTouchSide * 0.5f, OGMaterialSliderTouchSide, OGMaterialSliderTouchSide);
}

- (void)updateTrack
{
    CGRect bounds = self.bounds;
    CGRect thumbRect = [self thumbRectForBounds:bounds trackRect:[self trackRectForBounds:bounds] value:self.value];
    if (!CGRectEqualToRect(_trackView.frame, bounds))
        _trackView.frame = bounds;
    _trackView.handleX = CGRectGetMidX(thumbRect);
    _trackView.pressed = _pressed;
    [_trackView setNeedsDisplay];
}

- (void)layoutSubviews
{
    [super layoutSubviews];
    [self bringSubviewToFront:_trackView];
    [self updateTrack];
}

- (void)setValue:(float)value animated:(BOOL)animated
{
    [super setValue:value animated:animated];
    [self updateTrack];
}

- (void)setPressed:(BOOL)pressed
{
    _pressed = pressed;
    [self updateTrack];
}

- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    BOOL tracks = [super beginTrackingWithTouch:touch withEvent:event];
    [self setPressed:tracks];
    return tracks;
}

- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    BOOL tracks = [super continueTrackingWithTouch:touch withEvent:event];
    [self setPressed:tracks];
    return tracks;
}

- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event
{
    [super endTrackingWithTouch:touch withEvent:event];
    [self setPressed:NO];
}

- (void)cancelTrackingWithEvent:(UIEvent *)event
{
    [super cancelTrackingWithEvent:event];
    [self setPressed:NO];
}

@end
